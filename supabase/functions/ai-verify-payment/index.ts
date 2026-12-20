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

function isAllowedProofUrl(urlStr: string): boolean {
  try {
    const parsed = new URL(urlStr);
    if (parsed.protocol !== "https:") return false;
    const host = parsed.hostname.toLowerCase();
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

const PAYMENT_PROOF_PROMPT = `Actúa como un auditor bancario estricto. Analiza la imagen y determina si es un comprobante de pago o transferencia financiero legítimo (Pago Móvil, Transferencia Bancaria, Binance Pay, PayPal, Zelle, Zinli, etc.).

REGLAS DE RECHAZO INMEDIATO (es_comprobante = false, valido = false):
- Si la imagen es una foto personal, selfie, meme, paisaje, producto de tienda, captura de redes sociales (Instagram, TikTok), chat de WhatsApp sin comprobante, documento de texto genérico o imagen no financiera.
- Si la imagen está completamente ilegible, borrosa, cortada o no muestra datos de una transacción.

REGLAS DE EXTRACCIÓN (si es comprobante):
- tipo_pago: "pago_movil" (si es en Bolívares / bancos de Venezuela), "binance" (si es Binance Pay / USDT), "paypal" (si es PayPal), "zelle" (si es Zelle), "transferencia" (si es transferencia bancaria regular), "otro".
- monto: número decimal con el monto exacto pagado (sin símbolos).
- moneda: "VES", "USD", "USDT", "EUR".
- referencia: número de referencia, aprobación, transacción u orden (ej: "123456", "987654321").
- banco: nombre del banco emisor o receptor (ej: "Banesco", "Banco de Venezuela", "Mercantil", "Provincial", "BNC", "Bancaribe", "Bancamiga", etc.) o "N/A".
- telefono: número de teléfono visible asociado al pago móvil o Zelle (o "N/A").
- nombre: nombre o titular de quien transfiere (o "N/A").
- fecha: fecha de la transacción (o "N/A").

Devuelve EXCLUSIVAMENTE un objeto JSON válido con esta estructura:
{
  "es_comprobante": true,
  "valido": true,
  "motivo": "Comprobante verificado con éxito",
  "tipo_pago": "pago_movil",
  "monto": 2450.50,
  "moneda": "VES",
  "referencia": "123456",
  "banco": "Banesco",
  "telefono": "04141234567",
  "nombre": "Juan Perez",
  "fecha": "29/08/2026",
  "confianza": "alta"
}

Si NO es un comprobante o es inválido:
{
  "es_comprobante": false,
  "valido": false,
  "motivo": "La imagen no corresponde a un comprobante de pago o transferencia bancaria válido.",
  "tipo_pago": "desconocido",
  "monto": 0.0,
  "moneda": "USD",
  "referencia": "N/A",
  "banco": "N/A",
  "telefono": "N/A",
  "nombre": "N/A",
  "fecha": "N/A",
  "confianza": "baja"
}`;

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
    let imageBase64 = String(body?.image_base64 || "").trim();
    let mimeType = String(body?.mime_type || "image/jpeg").trim();

    if (!imageBase64 && body?.image_url) {
      const imageUrl = String(body.image_url).trim();
      if (!isAllowedProofUrl(imageUrl)) {
        return new Response(
          JSON.stringify({
            success: false,
            error: "URL del comprobante no permitida",
          }),
          {
            headers: { ...corsHeaders, "Content-Type": "application/json" },
            status: 400,
          },
        );
      }

      const imgRes = await fetch(imageUrl);
      if (!imgRes.ok) {
        throw new Error(`No se pudo descargar el comprobante (${imgRes.status})`);
      }
      const bytes = new Uint8Array(await imgRes.arrayBuffer());
      if (bytes.byteLength > MAX_IMAGE_BYTES) {
        throw new Error("El comprobante excede el tamaño máximo permitido (6 MB).");
      }
      mimeType = imgRes.headers.get("content-type") || "image/jpeg";
      imageBase64 = base64Encode(bytes);
    }

    if (!imageBase64) {
      return new Response(
        JSON.stringify({
          success: false,
          error: "Debes proporcionar image_url o image_base64",
        }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 400,
        },
      );
    }

    const result = await callVisionAI({
      supabase,
      prompt: PAYMENT_PROOF_PROMPT,
      imageBase64,
      mimeType,
      expectJson: true,
    });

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
    console.error("Error en ai-verify-payment:", err);
    return new Response(
      JSON.stringify({
        success: false,
        error: err?.message || "API_ERROR: error verificando comprobante",
      }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
        status: 500,
      },
    );
  }
});
