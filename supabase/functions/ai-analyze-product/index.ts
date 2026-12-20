import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { encode as base64Encode } from "https://deno.land/std@0.168.0/encoding/base64.ts";
import { callVisionAI } from "../_shared/ai_model_resolver.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const MAX_IMAGE_BYTES = 6 * 1024 * 1024; // 6 MB

function isAllowedImageUrl(urlStr: string): boolean {
  try {
    const parsed = new URL(urlStr);
    if (parsed.protocol !== "https:") return false;
    const host = parsed.hostname.toLowerCase();
    // Bloquear SSRF hacia redes locales o metadatos cloud
    if (
      host === "localhost" ||
      host.startsWith("127.") ||
      host.startsWith("10.") ||
      host.startsWith("192.168.") ||
      host.startsWith("169.254.") ||
      host.endsWith(".local")
    ) {
      return false;
    }
    return true;
  } catch {
    return false;
  }
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders, status: 204 });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
      return new Response(
        JSON.stringify({ success: false, error: "No autorizado" }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 401,
        },
      );
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    const jwt = authHeader.replace("Bearer ", "").trim();
    const {
      data: { user },
      error: authErr,
    } = await supabase.auth.getUser(jwt);
    if (authErr || !user) {
      return new Response(
        JSON.stringify({ success: false, error: "Sesión inválida" }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 401,
        },
      );
    }

    const body = await req.json();
    const mode: "analyze" | "search_keyword" =
      body?.mode === "search_keyword" ? "search_keyword" : "analyze";
    let imageBase64 = String(body?.image_base64 || "").trim();
    let mimeType = String(body?.mime_type || "image/jpeg").trim();

    if (!imageBase64 && body?.image_url) {
      const imageUrl = String(body.image_url).trim();
      if (!isAllowedImageUrl(imageUrl)) {
        return new Response(
          JSON.stringify({ success: false, error: "URL de imagen no permitida" }),
          {
            headers: { ...corsHeaders, "Content-Type": "application/json" },
            status: 400,
          },
        );
      }
      const imgRes = await fetch(imageUrl);
      if (!imgRes.ok) {
        throw new Error(`No se pudo descargar la imagen (${imgRes.status})`);
      }
      const bytes = new Uint8Array(await imgRes.arrayBuffer());
      if (bytes.byteLength > MAX_IMAGE_BYTES) {
        throw new Error("La imagen excede el tamaño máximo permitido (6 MB).");
      }
      mimeType = imgRes.headers.get("content-type") || "image/jpeg";
      imageBase64 = base64Encode(bytes);
    }

    if (!imageBase64) {
      return new Response(
        JSON.stringify({
          success: false,
          error: "Debes proporcionar image_base64 o image_url",
        }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 400,
        },
      );
    }

    const prompt =
      mode === "search_keyword"
        ? "Dime el nombre genérico, marca o modelo del producto principal y enfocado en la imagen para buscarlo en una base de datos. Enfócate SOLO en el objeto principal, ignorando el fondo y cualquier otro elemento secundario. Sé muy breve, máximo 3 a 5 palabras, sin signos de puntuación, solo las palabras clave."
        : `Analiza esta imagen de un producto comercial.
Enfócate EXCLUSIVAMENTE en el producto principal y enfocado, ignorando completamente el fondo y elementos secundarios.
Extrae la siguiente información en formato JSON estricto:
{
  "nombre": "string (el nombre más probable del producto, breve y claro)",
  "descripcion": "string (una descripción detallada y atractiva para venta, resaltando beneficios)",
  "precio_estimado": 0.0,
  "categoria_sugerida": "string (una categoría general para el producto)",
  "caracteristicas": ["punto clave 1", "punto clave 2"]
}
Si no puedes encontrar algún dato, pon null. No añadas texto fuera del JSON.`;

    const result = await callVisionAI({
      supabase,
      prompt,
      imageBase64,
      mimeType,
      expectJson: mode === "analyze",
    });

    if (mode === "search_keyword") {
      return new Response(
        JSON.stringify({
          success: true,
          keyword: result.text.trim(),
          provider: result.provider,
          model: result.model,
        }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 200,
        },
      );
    }

    const cleanJson = result.text
      .replace(/```json/gi, "")
      .replace(/```/g, "")
      .trim();
    const parsed = JSON.parse(cleanJson);

    return new Response(
      JSON.stringify({
        success: true,
        data: parsed,
        provider: result.provider,
        model: result.model,
      }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
        status: 200,
      },
    );
  } catch (err: any) {
    console.error("Error en ai-analyze-product:", err);
    return new Response(
      JSON.stringify({
        success: false,
        error: err?.message || "Error procesando imagen con IA",
      }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
        status: 500,
      },
    );
  }
});
