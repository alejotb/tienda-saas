import { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2";

export interface VisionAIResult {
  text: string;
  provider: "gemini" | "openrouter";
  model: string;
}

const CACHE_TTL_MS = 24 * 60 * 60 * 1000; // 24 horas

const DEFAULT_GEMINI_MODELS = [
  "gemini-2.5-flash",
  "gemini-2.5-flash-lite",
  "gemini-2.0-flash",
  "gemini-flash-latest",
];

const DEFAULT_OPENROUTER_MODELS = [
  "google/gemini-2.0-flash-exp:free",
  "meta-llama/llama-3.2-11b-vision-instruct:free",
  "qwen/qwen2.5-vl-72b-instruct:free",
];

/**
 * Ordena modelos Gemini activos de más reciente y rápido a menos reciente,
 * filtrando automáticamente modelos descontinuados, de embeddings, audio o video.
 */
function rankGeminiModels(rawModels: any[]): string[] {
  const candidates: { name: string; score: number }[] = [];

  for (const m of rawModels) {
    const fullName = String(m?.name || "");
    const name = fullName.replace(/^models\//, "");
    const methods: string[] = Array.isArray(m?.supportedGenerationMethods)
      ? m.supportedGenerationMethods
      : [];

    if (!name.startsWith("gemini-")) continue;
    if (!methods.includes("generateContent")) continue;

    const lower = name.toLowerCase();
    // Descartar modelos no multimodales/texto, obsoletos o experimentales incompatibles
    if (
      lower.includes("embedding") ||
      lower.includes("aqa") ||
      lower.includes("imagen") ||
      lower.includes("veo") ||
      lower.includes("tts") ||
      lower.includes("audio") ||
      lower.includes("live") ||
      lower.includes("robotics") ||
      lower.includes("computer-use") ||
      lower.includes("gemini-1.0") ||
      lower.includes("gemini-pro-vision")
    ) {
      continue;
    }

    // Extraer versión numérica principal (ej: gemini-3.1-flash -> 3.1)
    const versionMatch = lower.match(/gemini-(\d+(?:\.\d+)?)/);
    const versionNum = versionMatch ? parseFloat(versionMatch[1]) : 1.5;

    let score = versionNum * 100;
    if (lower.includes("flash-lite")) {
      score += 25;
    } else if (lower.includes("flash")) {
      score += 35;
    } else if (lower.includes("pro")) {
      score += 10;
    }

    // Penalizar snapshots muy viejos o previews frente a estables de la misma versión
    if (lower.includes("exp")) score -= 8;
    if (lower.includes("preview")) score -= 4;
    if (lower.includes("-001") || lower.includes("-002")) score -= 2;

    candidates.push({ name, score });
  }

  candidates.sort((a, b) => b.score - a.score);
  const unique = Array.from(new Set(candidates.map((c) => c.name)));
  return unique.slice(0, 6);
}

/**
 * Descubre modelos de visión activos en Google Gemini API.
 */
async function discoverGeminiModels(apiKey: string): Promise<string[]> {
  try {
    const res = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models?key=${encodeURIComponent(apiKey)}&pageSize=100`,
      { method: "GET" },
    );
    if (!res.ok) return DEFAULT_GEMINI_MODELS;
    const json = await res.json();
    const ranked = rankGeminiModels(json?.models || []);
    return ranked.length > 0 ? ranked : DEFAULT_GEMINI_MODELS;
  } catch (err) {
    console.error("Error descubriendo modelos Gemini:", err);
    return DEFAULT_GEMINI_MODELS;
  }
}

/**
 * Descubre modelos de visión activos en OpenRouter (priorizando los gratuitos / rápidos).
 */
async function discoverOpenRouterModels(apiKey: string): Promise<string[]> {
  try {
    const res = await fetch("https://openrouter.ai/api/v1/models", {
      method: "GET",
      headers: {
        Authorization: `Bearer ${apiKey}`,
      },
    });
    if (!res.ok) return DEFAULT_OPENROUTER_MODELS;
    const json = await res.json();
    const models: any[] = Array.isArray(json?.data) ? json.data : [];

    const freeVision: string[] = [];
    const paidVision: string[] = [];

    for (const m of models) {
      const id = String(m?.id || "");
      const inputMods: string[] = Array.isArray(m?.architecture?.input_modalities)
        ? m.architecture.input_modalities
        : [];
      const modality = String(m?.architecture?.modality || "").toLowerCase();
      const supportsImage =
        inputMods.includes("image") || modality.includes("image");
      if (!supportsImage || !id) continue;

      if (id.endsWith(":free")) {
        freeVision.push(id);
      } else if (
        id.includes("gemini") ||
        id.includes("gpt-4o-mini") ||
        id.includes("qwen")
      ) {
        paidVision.push(id);
      }
    }

    const combined = [...freeVision.slice(0, 4), ...paidVision.slice(0, 2)];
    return combined.length > 0 ? combined : DEFAULT_OPENROUTER_MODELS;
  } catch (err) {
    console.error("Error descubriendo modelos OpenRouter:", err);
    return DEFAULT_OPENROUTER_MODELS;
  }
}

/**
 * Lee la caché `ia_config_cache` o la refresca automáticamente desde internet cada 24h
 * (o inmediatamente si `forceRefresh = true` tras detectar un modelo descontinuado).
 */
export async function getActiveModels(
  supabase: SupabaseClient,
  provider: "gemini" | "openrouter",
  apiKey: string,
  forceRefresh = false,
): Promise<string[]> {
  const defaults =
    provider === "gemini" ? DEFAULT_GEMINI_MODELS : DEFAULT_OPENROUTER_MODELS;

  if (!forceRefresh) {
    try {
      const { data } = await supabase
        .from("ia_config_cache")
        .select("modelos_activos, actualizado_at")
        .eq("proveedor", provider)
        .maybeSingle();

      if (data && Array.isArray(data.modelos_activos) && data.modelos_activos.length > 0) {
        const updatedAt = data.actualizado_at ? new Date(data.actualizado_at).getTime() : 0;
        if (Date.now() - updatedAt < CACHE_TTL_MS) {
          return data.modelos_activos.map((m: unknown) => String(m));
        }
      }
    } catch (e) {
      console.warn("No se pudo leer ia_config_cache:", e);
    }
  }

  const discovered =
    provider === "gemini"
      ? await discoverGeminiModels(apiKey)
      : await discoverOpenRouterModels(apiKey);

  try {
    await supabase.from("ia_config_cache").upsert({
      proveedor: provider,
      modelos_activos: discovered,
      modelo_vision_preferido: discovered[0] ?? defaults[0],
      modelo_texto_preferido: discovered[0] ?? defaults[0],
      actualizado_at: new Date().toISOString(),
    });
  } catch (e) {
    console.warn("No se pudo actualizar ia_config_cache:", e);
  }

  return discovered.length > 0 ? discovered : defaults;
}

function getGeminiApiKeys(): string[] {
  const raw =
    Deno.env.get("GEMINI_API_KEYS") || Deno.env.get("GEMINI_API_KEY") || "";
  return raw
    .split(",")
    .map((k) => k.trim())
    .filter((k) => k.length > 0);
}

/**
 * Invoca visión multimodal con descubrimiento automático de modelos actuales,
 * rotación de claves Gemini, auto-refresco ante 404/modelos retirados y fallback a OpenRouter.
 */
export async function callVisionAI(params: {
  supabase: SupabaseClient;
  prompt: string;
  imageBase64: string;
  mimeType?: string;
  expectJson?: boolean;
}): Promise<VisionAIResult> {
  const { supabase, prompt, imageBase64, expectJson = true } = params;
  const mimeType = params.mimeType || "image/jpeg";

  const geminiKeys = getGeminiApiKeys();
  const openRouterKey = (Deno.env.get("OPENROUTER_API_KEY") || "").trim();

  if (geminiKeys.length === 0 && !openRouterKey) {
    throw new Error("No hay proveedores de IA configurados en Supabase Secrets.");
  }

  let lastError = "Sin respuesta de proveedores de IA";

  // 1. Intentar Google Gemini con modelos descubiertos dinámicamente
  if (geminiKeys.length > 0) {
    let models = await getActiveModels(supabase, "gemini", geminiKeys[0], false);
    let refreshedOnce = false;

    for (const apiKey of geminiKeys) {
      for (let idx = 0; idx < models.length; idx++) {
        const model = models[idx];
        try {
          const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent?key=${encodeURIComponent(apiKey)}`;
          const payload: Record<string, unknown> = {
            contents: [
              {
                parts: [
                  { text: prompt },
                  {
                    inline_data: {
                      mime_type: mimeType,
                      data: imageBase64,
                    },
                  },
                ],
              },
            ],
            generationConfig: {
              temperature: 0.1,
              ...(expectJson ? { responseMimeType: "application/json" } : {}),
            },
          };

          const res = await fetch(url, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify(payload),
          });

          if (res.ok) {
            const json = await res.json();
            const text =
              json?.candidates?.[0]?.content?.parts
                ?.map((p: any) => p?.text || "")
                .join("")
                .trim() || "";
            if (text) {
              return { text, provider: "gemini", model };
            }
          } else {
            const errText = await res.text();
            lastError = `Gemini ${model} HTTP ${res.status}: ${errText.slice(0, 200)}`;
            console.warn(lastError);

            // Si el modelo fue descontinuado (404), refrescamos el catálogo en vivo una vez
            if (res.status === 404 && !refreshedOnce) {
              refreshedOnce = true;
              models = await getActiveModels(supabase, "gemini", apiKey, true);
              idx = -1; // reiniciar con la nueva lista
              continue;
            }

            // Si la cuota de esta API key está agotada (429), rotar a la siguiente key
            if (res.status === 429) {
              break;
            }
          }
        } catch (err: any) {
          lastError = `Gemini ${model} error: ${err?.message || err}`;
          console.warn(lastError);
        }
      }
    }
  }

  // 2. Fallback a OpenRouter con modelos de visión descubiertos dinámicamente
  if (openRouterKey) {
    let orModels = await getActiveModels(
      supabase,
      "openrouter",
      openRouterKey,
      false,
    );
    let refreshedOr = false;

    for (let idx = 0; idx < orModels.length; idx++) {
      const model = orModels[idx];
      try {
        const res = await fetch("https://openrouter.ai/api/v1/chat/completions", {
          method: "POST",
          headers: {
            Authorization: `Bearer ${openRouterKey}`,
            "Content-Type": "application/json",
            "HTTP-Referer": "https://bottekia.com",
            "X-Title": "Bottekia",
          },
          body: JSON.stringify({
            model,
            messages: [
              {
                role: "user",
                content: [
                  { type: "text", text: prompt },
                  {
                    type: "image_url",
                    image_url: {
                      url: `data:${mimeType};base64,${imageBase64}`,
                    },
                  },
                ],
              },
            ],
            ...(expectJson ? { response_format: { type: "json_object" } } : {}),
          }),
        });

        if (res.ok) {
          const json = await res.json();
          const text = String(json?.choices?.[0]?.message?.content || "").trim();
          if (text) {
            return { text, provider: "openrouter", model };
          }
        } else {
          const errText = await res.text();
          lastError = `OpenRouter ${model} HTTP ${res.status}: ${errText.slice(0, 200)}`;
          console.warn(lastError);

          if (res.status === 404 && !refreshedOr) {
            refreshedOr = true;
            orModels = await getActiveModels(
              supabase,
              "openrouter",
              openRouterKey,
              true,
            );
            idx = -1;
            continue;
          }
        }
      } catch (err: any) {
        lastError = `OpenRouter ${model} error: ${err?.message || err}`;
        console.warn(lastError);
      }
    }
  }

  throw new Error(`API_ERROR: ${lastError}`);
}
