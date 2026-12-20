import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-wc-webhook-topic, x-wc-webhook-resource, x-wc-webhook-event, x-wc-webhook-signature, x-wc-webhook-id, x-wc-webhook-delivery-id",
  "Access-Control-Allow-Methods": "POST, GET, OPTIONS",
};

function timingSafeEqual(a: string, b: string): boolean {
  const encoder = new TextEncoder();
  const ab = encoder.encode(a);
  const bb = encoder.encode(b);
  if (ab.length !== bb.length) return false;
  let diff = 0;
  for (let i = 0; i < ab.length; i++) {
    diff |= ab[i] ^ bb[i];
  }
  return diff === 0;
}

function mapWooStatus(status: string): string {
  switch (status?.toLowerCase()) {
    case "completed":
      return "completado";
    case "processing":
      return "procesando";
    case "pending":
      return "pendiente";
    case "on-hold":
      return "en_espera";
    case "cancelled":
      return "cancelado";
    case "refunded":
      return "reembolsado";
    case "failed":
      return "fallido";
    default:
      return status || "pendiente";
  }
}

function parseWooDate(dateGmt?: string, dateLocal?: string): string {
  if (dateGmt && typeof dateGmt === "string" && dateGmt.trim()) {
    const clean = dateGmt.trim();
    return clean.endsWith("Z") ? clean : `${clean}Z`;
  }
  if (dateLocal && typeof dateLocal === "string" && dateLocal.trim()) {
    const parsed = new Date(dateLocal.trim());
    if (!isNaN(parsed.getTime())) {
      return parsed.toISOString();
    }
  }
  return new Date().toISOString();
}

function extractNoteKey(nota: string): string {
  const idx = nota.indexOf(" (");
  return idx > 0 ? nota.slice(0, idx).trim() : nota.trim();
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders, status: 204 });
  }
  if (req.method === "HEAD") {
    return new Response(null, { headers: corsHeaders, status: 200 });
  }
  if (req.method === "GET") {
    return new Response("OK", {
      headers: { ...corsHeaders, "Content-Type": "text/plain" },
      status: 200,
    });
  }

  const startTime = Date.now();
  const topic = req.headers.get("x-wc-webhook-topic") || "";
  const resource = req.headers.get("x-wc-webhook-resource") || "";
  const signature = req.headers.get("x-wc-webhook-signature") || "";

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") || "";
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
    if (!supabaseUrl || !supabaseServiceKey) {
      throw new Error("Configuración de Supabase incompleta");
    }

    const supabase = createClient(supabaseUrl, supabaseServiceKey);
    const reqUrl = new URL(req.url);
    const tiendaId = (reqUrl.searchParams.get("tienda_id") || "").trim();

    if (!tiendaId) {
      return new Response(
        JSON.stringify({
          success: false,
          error: "Falta el parámetro tienda_id en la URL del webhook",
        }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 400,
        },
      );
    }

    // Buscar webhook_secret por tienda en tienda_integraciones (fail-closed)
    const { data: integ } = await supabase
      .from("tienda_integraciones")
      .select("activa, credenciales")
      .eq("tienda_id", tiendaId)
      .eq("tipo", "woocommerce")
      .maybeSingle();

    const creds = (integ?.credenciales || {}) as Record<string, any>;
    const webhookSecret = String(
      creds.webhook_secret || Deno.env.get("WOO_WEBHOOK_SECRET") || "",
    ).trim();

    if (!webhookSecret) {
      return new Response(
        JSON.stringify({
          success: false,
          error: "Webhook secret no configurado para esta tienda",
        }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 503,
        },
      );
    }

    const rawBody = await req.text();

    // Permitir ping inicial solo si trae firma válida o payload handshake estándar
    if (!signature) {
      return new Response(
        JSON.stringify({ success: false, error: "Falta firma HMAC del webhook" }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 401,
        },
      );
    }

    const key = await crypto.subtle.importKey(
      "raw",
      new TextEncoder().encode(webhookSecret),
      { name: "HMAC", hash: "SHA-256" },
      false,
      ["sign"],
    );
    const mac = await crypto.subtle.sign(
      "HMAC",
      key,
      new TextEncoder().encode(rawBody),
    );
    const expected = btoa(String.fromCharCode(...new Uint8Array(mac)));
    if (!timingSafeEqual(expected, signature)) {
      return new Response(
        JSON.stringify({ success: false, error: "Firma de webhook inválida" }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 401,
        },
      );
    }

    let body: any = null;
    try {
      body = rawBody ? JSON.parse(rawBody) : null;
    } catch {
      body = null;
    }

    if (
      topic === "action.woocommerce_webhook_payload_delivery" ||
      (body && body.webhook_id && !body.id)
    ) {
      return new Response(
        JSON.stringify({ success: true, message: "Webhook handshake OK" }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 200,
        },
      );
    }

    if (!body) {
      return new Response(
        JSON.stringify({ success: false, error: "Cuerpo de solicitud vacío" }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 400,
        },
      );
    }

    // 2. EVENTO PEDIDO
    if (
      topic.startsWith("order.") ||
      resource === "order" ||
      (body.id && Array.isArray(body.line_items))
    ) {
      const order = body;
      const clientEmail = order.billing?.email?.toLowerCase()?.trim() || "";
      const customerName =
        `${order.billing?.first_name || "Cliente"} ${order.billing?.last_name || ""}`.trim();

      let assignedUserId: string | null = null;
      if (clientEmail) {
        const { data: matchedUser } = await supabase
          .from("usuarios")
          .select("id")
          .eq("email", clientEmail)
          .limit(1)
          .maybeSingle();
        if (matchedUser?.id) assignedUserId = matchedUser.id;
      }

      const mappedStatus = mapWooStatus(order.status);
      const totalPrice = parseFloat(order.total || "0") || 0;
      const isPaid = mappedStatus === "completado" || mappedStatus === "procesando";
      const orderDate = parseWooDate(order.date_created_gmt, order.date_created);

      const shippingInfo = order.shipping?.address_1
        ? {
            direccion: `${order.shipping.address_1}, ${order.shipping.city || ""}`.trim(),
            nombre: `${order.shipping.first_name || ""} ${order.shipping.last_name || ""}`.trim(),
            telefono: order.shipping.phone || order.billing?.phone || "",
          }
        : {
            direccion: order.billing?.address_1 || "Entrega en tienda",
            nombre: customerName,
            telefono: order.billing?.phone || "",
          };

      const paymentInfo = {
        tipo: order.payment_method_title || order.payment_method || "WooCommerce",
        email: order.billing?.email || "",
        nombre: customerName,
        referencia: order.transaction_id || `WooCommerce #${order.id}`,
        fecha_registro: orderDate,
        numeroTelefono: order.billing?.phone || "",
        currency: order.currency || "USD",
        payment_method: order.payment_method || "",
      };

      const orderPayload: any = {
        tienda_id: tiendaId,
        id_woo: order.id,
        pedido_nombre: `Order #${order.id}`,
        nombre_cliente: customerName,
        email_cliente: order.billing?.email || null,
        telefono_cliente: order.billing?.phone || null,
        total_price: totalPrice,
        status: mappedStatus,
        created_at: orderDate,
        shipping_address: shippingInfo,
        datos_pago: paymentInfo,
        saldo_pendiente: isPaid ? 0.0 : totalPrice,
        paid_amount_usd: isPaid ? totalPrice : 0.0,
      };
      if (assignedUserId) orderPayload.cliente_id = assignedUserId;

      const { data: dbOrder, error: orderErr } = await supabase
        .from("pedidos")
        .upsert([orderPayload], { onConflict: "id_woo" })
        .select("id")
        .maybeSingle();

      if (orderErr || !dbOrder) {
        throw new Error(`Error guardando pedido #${order.id}: ${orderErr?.message}`);
      }

      const dbOrderId = dbOrder.id;
      const lineItems = order.line_items || [];
      const isPaidOrActive =
        mappedStatus === "completado" ||
        mappedStatus === "procesando" ||
        mappedStatus === "en_espera" ||
        mappedStatus === "pendiente";

      const { data: existingLogs } = await supabase
        .from("inventory_logs")
        .select("notas")
        .eq("tienda_id", tiendaId)
        .like("notas", `%Venta Woo #${order.id}%`);

      const existingLogKeys = new Set(
        (existingLogs || []).map((l: any) => extractNoteKey(String(l.notas || ""))),
      );
      let movementsCreated = 0;

      for (const item of lineItems) {
        const targetWooId =
          item.variation_id && item.variation_id > 0
            ? item.variation_id
            : item.product_id;

        let { data: matchedProduct } = await supabase
          .from("productos")
          .select("id, stock, nombre")
          .eq("tienda_id", tiendaId)
          .eq("id_woo", targetWooId)
          .limit(1)
          .maybeSingle();

        if (!matchedProduct && item.product_id && item.product_id !== targetWooId) {
          const { data: fallbackProd } = await supabase
            .from("productos")
            .select("id, stock, nombre")
            .eq("tienda_id", tiendaId)
            .eq("id_woo", item.product_id)
            .limit(1)
            .maybeSingle();
          matchedProduct = fallbackProd;
        }

        if (matchedProduct) {
          const itemPrice = parseFloat(item.price || item.total || "0") || 0;
          const itemQty = item.quantity || 1;

          const { data: existingItem } = await supabase
            .from("pedido_items")
            .select("id")
            .eq("pedido_id", dbOrderId)
            .eq("product_id", matchedProduct.id)
            .limit(1);

          if (!existingItem || existingItem.length === 0) {
            await supabase.from("pedido_items").insert([
              {
                tienda_id: tiendaId,
                pedido_id: dbOrderId,
                product_id: matchedProduct.id,
                quantity: itemQty,
                price_at_purchase: itemPrice,
              },
            ]);
          }

          const uniqueNoteKey = `Venta Woo #${order.id} - Item #${item.id}`;
          if (isPaidOrActive && !existingLogKeys.has(uniqueNoteKey)) {
            const logPayload: any = {
              tienda_id: tiendaId,
              producto_id: matchedProduct.id,
              cantidad: -itemQty,
              tipo_operacion: "venta_woo",
              notas: `${uniqueNoteKey} (${customerName} - ${matchedProduct.nombre})`,
              created_at: orderDate,
            };
            if (assignedUserId) logPayload.usuario_id = assignedUserId;

            const { error: logErr } = await supabase
              .from("inventory_logs")
              .insert([logPayload]);

            if (!logErr) {
              existingLogKeys.add(uniqueNoteKey);
              movementsCreated++;
              const currentStock =
                typeof matchedProduct.stock === "number" ? matchedProduct.stock : 0;
              const newStock = Math.max(0, currentStock - itemQty);
              await supabase
                .from("productos")
                .update({ stock: newStock })
                .eq("id", matchedProduct.id)
                .eq("tienda_id", tiendaId);
            }
          }
        }
      }

      return new Response(
        JSON.stringify({
          success: true,
          order_id: order.id,
          pedido_id: dbOrderId,
          status: mappedStatus,
          movements_created: movementsCreated,
          duration_ms: Date.now() - startTime,
        }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 200,
        },
      );
    }

    // 3. EVENTO PRODUCTO
    if (topic.startsWith("product.") || resource === "product") {
      const p = body;
      const { data: existingProd } = await supabase
        .from("productos")
        .select("image_path, descripcion")
        .eq("tienda_id", tiendaId)
        .eq("id_woo", p.id)
        .limit(1)
        .maybeSingle();

      const wooImgUrls = (p.images || [])
        .map((img: any) => img.src)
        .filter(Boolean);
      const finalImgUrls =
        wooImgUrls.length > 0 ? wooImgUrls : existingProd?.image_path || [];
      const wooDesc = p.description || p.short_description || "";
      const finalDesc =
        wooDesc.trim() !== "" ? wooDesc : existingProd?.descripcion || "";
      const catIds = (p.categories || []).map((c: any) => c.id);
      const price = parseFloat(p.price || p.regular_price || "0") || 0;
      const stock =
        typeof p.stock_quantity === "number" ? p.stock_quantity : p.in_stock ? 10 : 0;

      await supabase.from("productos").upsert(
        [
          {
            tienda_id: tiendaId,
            id_woo: p.id,
            nombre: p.name,
            descripcion: finalDesc,
            precio: price,
            stock: stock,
            image_path: finalImgUrls,
            categoria_id_woo: catIds,
            sku: p.sku || null,
            parent_id_woo: null,
            es_variacion: false,
            es_variable: p.type === "variable",
            activo: true,
            atributos: p.attributes || [],
          },
        ],
        { onConflict: "id_woo" },
      );

      return new Response(
        JSON.stringify({
          success: true,
          product_id: p.id,
          duration_ms: Date.now() - startTime,
        }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 200,
        },
      );
    }

    return new Response(
      JSON.stringify({
        success: true,
        message: "Evento ignorado o no reconocido",
        topic,
      }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
        status: 200,
      },
    );
  } catch (err: any) {
    console.error(`🔥 Error procesando Webhook WooCommerce: ${err?.message || err}`);
    return new Response(
      JSON.stringify({
        success: false,
        error: err?.message || "Error procesando webhook",
      }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
        status: 500,
      },
    );
  }
});
