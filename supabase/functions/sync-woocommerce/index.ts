import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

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

  const startTime = Date.now();
  const logs: string[] = [];
  const log = (msg: string) => {
    console.log(msg);
    logs.push(`[${new Date().toISOString()}] ${msg}`);
  };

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

    const supabaseUrl = Deno.env.get("SUPABASE_URL") || "";
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
    if (!supabaseUrl || !supabaseServiceKey) {
      throw new Error("Configuración de Supabase incompleta");
    }

    const supabase = createClient(supabaseUrl, supabaseServiceKey);

    const jwt = authHeader.replace("Bearer ", "").trim();
    const {
      data: { user: caller },
      error: authErr,
    } = await supabase.auth.getUser(jwt);
    if (authErr || !caller) {
      return new Response(
        JSON.stringify({ success: false, error: "Token de sesión inválido" }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 401,
        },
      );
    }

    const body = await req.json().catch(() => ({}));
    const tiendaId = String(body?.tienda_id || "").trim();
    const target = String(body?.target || "all"); // 'all', 'categories', 'products', 'orders'

    if (!tiendaId) {
      return new Response(
        JSON.stringify({
          success: false,
          error: "Falta el identificador de tienda (tienda_id)",
        }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 400,
        },
      );
    }

    // Verificar permisos del usuario sobre la tienda
    const { data: userProfile } = await supabase
      .from("usuarios")
      .select("rol")
      .eq("id", caller.id)
      .maybeSingle();
    const isSuperAdmin = userProfile?.rol === "super_admin";

    const { data: store } = await supabase
      .from("tiendas")
      .select("id, dueno_id, woo_habilitado")
      .eq("id", tiendaId)
      .maybeSingle();

    if (!store) {
      return new Response(
        JSON.stringify({ success: false, error: "Tienda no encontrada" }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 404,
        },
      );
    }

    let isAuthorized = isSuperAdmin || store.dueno_id === caller.id;
    if (!isAuthorized) {
      const { data: member } = await supabase
        .from("tienda_miembros")
        .select("rol_etiqueta, permisos, activo")
        .eq("tienda_id", tiendaId)
        .eq("usuario_id", caller.id)
        .eq("activo", true)
        .maybeSingle();
      if (
        member &&
        (member.rol_etiqueta === "administrador" ||
          member.permisos?.gestionar_productos === true ||
          member.permisos?.configurar_tienda === true)
      ) {
        isAuthorized = true;
      }
    }

    if (!isAuthorized) {
      return new Response(
        JSON.stringify({
          success: false,
          error: "No tienes permisos para sincronizar esta tienda",
        }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 403,
        },
      );
    }

    // Cargar credenciales de WooCommerce desde tienda_integraciones (multi-tenant)
    const { data: integ } = await supabase
      .from("tienda_integraciones")
      .select("activa, credenciales")
      .eq("tienda_id", tiendaId)
      .eq("tipo", "woocommerce")
      .maybeSingle();

    const creds = (integ?.credenciales || {}) as Record<string, any>;
    const rawUrl = String(
      creds.url || creds.store_url || (isSuperAdmin ? Deno.env.get("WOO_URL") || "" : ""),
    ).trim();
    const wooKey = String(
      creds.consumer_key || creds.key || (isSuperAdmin ? Deno.env.get("WOO_KEY") || "" : ""),
    ).trim();
    const wooSecret = String(
      creds.consumer_secret || creds.secret || (isSuperAdmin ? Deno.env.get("WOO_SECRET") || "" : ""),
    ).trim();

    if (!rawUrl || !wooKey || !wooSecret) {
      return new Response(
        JSON.stringify({
          success: false,
          error:
            "WooCommerce no está configurado para esta tienda. Configura URL, Consumer Key y Secret en Integraciones.",
        }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 400,
        },
      );
    }

    const cleanOrigin = rawUrl.replace(/\/+$/, "");
    const wooBaseUrl = cleanOrigin.includes("/wp-json/wc/")
      ? cleanOrigin
      : `${cleanOrigin}/wp-json/wc/v3`;

    const wooHeaders = {
      Authorization: `Basic ${btoa(`${wooKey}:${wooSecret}`)}`,
      "Content-Type": "application/json",
    };

    log(`🚀 Iniciando sincronización WooCommerce para tienda ${tiendaId} (Target: ${target})...`);

    const resultSummary: Record<string, number> = {
      categories_synced: 0,
      products_synced: 0,
      variations_synced: 0,
      orders_synced: 0,
      movements_created: 0,
    };

    // ==========================================
    // 1. SINCRONIZACIÓN DE CATEGORÍAS
    // ==========================================
    if (target === "all" || target === "categories") {
      const catRes = await fetch(
        `${wooBaseUrl}/products/categories?per_page=100&hide_empty=false`,
        { headers: wooHeaders },
      );

      if (!catRes.ok) {
        log(`❌ Error consultando categorías Woo: ${catRes.status}`);
      } else {
        const categories: any[] = await catRes.json();
        const { data: existingCategories } = await supabase
          .from("categorias")
          .select("id, id_woo, photo_path, descripcion")
          .eq("tienda_id", tiendaId);

        const existingPhotoMap = new Map<number, string>();
        const existingDescMap = new Map<number, string>();
        (existingCategories || []).forEach((c: any) => {
          if (c.id_woo) {
            if (c.photo_path) existingPhotoMap.set(c.id_woo, c.photo_path);
            if (c.descripcion) existingDescMap.set(c.id_woo, c.descripcion);
          }
        });

        const categoriesToUpsert = categories.map((cat) => {
          const wooPhoto =
            cat.image?.src && typeof cat.image.src === "string" && cat.image.src.trim() !== ""
              ? cat.image.src
              : null;
          return {
            tienda_id: tiendaId,
            id_woo: cat.id,
            nombre: cat.name,
            photo_path: wooPhoto || existingPhotoMap.get(cat.id) || null,
            slug: cat.slug || null,
            descripcion:
              cat.description && cat.description.trim() !== ""
                ? cat.description
                : existingDescMap.get(cat.id) || null,
            activo: true,
          };
        });

        if (categoriesToUpsert.length > 0) {
          const { error: upsertCatErr } = await supabase
            .from("categorias")
            .upsert(categoriesToUpsert, { onConflict: "id_woo" });

          if (upsertCatErr) {
            log(`⚠️ Error upsert categorías: ${upsertCatErr.message}`);
          } else {
            resultSummary.categories_synced = categoriesToUpsert.length;
          }

          const { data: allDbCats } = await supabase
            .from("categorias")
            .select("id, id_woo")
            .eq("tienda_id", tiendaId);

          if (allDbCats) {
            const wooToNativeMap = new Map<number, string>();
            allDbCats.forEach((c: any) => {
              if (c.id_woo) wooToNativeMap.set(c.id_woo, c.id);
            });

            for (const cat of categories) {
              if (cat.parent && cat.parent > 0) {
                const nativeParentId = wooToNativeMap.get(cat.parent);
                const nativeId = wooToNativeMap.get(cat.id);
                if (nativeParentId && nativeId) {
                  await supabase
                    .from("categorias")
                    .update({ parent_id: nativeParentId })
                    .eq("id", nativeId)
                    .eq("tienda_id", tiendaId);
                }
              }
            }
          }
        }
      }
    }

    // ==========================================
    // 2. SINCRONIZACIÓN DE PRODUCTOS Y VARIACIONES
    // ==========================================
    if (target === "all" || target === "products") {
      const { data: existingProducts } = await supabase
        .from("productos")
        .select("id_woo, image_path, descripcion")
        .eq("tienda_id", tiendaId);

      const existingProdImgMap = new Map<number, string[]>();
      const existingProdDescMap = new Map<number, string>();
      (existingProducts || []).forEach((p: any) => {
        if (p.id_woo) {
          if (Array.isArray(p.image_path) && p.image_path.length > 0) {
            existingProdImgMap.set(p.id_woo, p.image_path);
          }
          if (p.descripcion) existingProdDescMap.set(p.id_woo, p.descripcion);
        }
      });

      let page = 1;
      let hasMore = true;
      let totalProducts = 0;
      let totalVariations = 0;

      while (hasMore) {
        const prodRes = await fetch(
          `${wooBaseUrl}/products?per_page=100&page=${page}&status=publish`,
          { headers: wooHeaders },
        );
        if (!prodRes.ok) {
          log(`❌ Error productos página ${page}: ${prodRes.status}`);
          break;
        }
        const products: any[] = await prodRes.json();
        if (!products || products.length === 0) break;

        const batchProductsToUpsert: any[] = [];
        for (const p of products) {
          const catIds = (p.categories || []).map((c: any) => c.id);
          const wooImgUrls = (p.images || [])
            .map((img: any) => img.src)
            .filter(Boolean);
          const finalImgUrls =
            wooImgUrls.length > 0 ? wooImgUrls : existingProdImgMap.get(p.id) || [];
          const wooDesc = p.description || p.short_description || "";
          const finalDesc =
            wooDesc.trim() !== "" ? wooDesc : existingProdDescMap.get(p.id) || "";
          const price = parseFloat(p.price || p.regular_price || "0") || 0;
          const stock =
            typeof p.stock_quantity === "number" ? p.stock_quantity : p.in_stock ? 10 : 0;

          batchProductsToUpsert.push({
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
          });
          totalProducts++;

          if (p.type === "variable") {
            try {
              const varRes = await fetch(
                `${wooBaseUrl}/products/${p.id}/variations?per_page=100`,
                { headers: wooHeaders },
              );
              if (varRes.ok) {
                const variations: any[] = await varRes.json();
                for (const v of variations) {
                  const varPrice =
                    parseFloat(v.price || v.regular_price || p.price || "0") || 0;
                  const varStock =
                    typeof v.stock_quantity === "number"
                      ? v.stock_quantity
                      : v.in_stock
                        ? 10
                        : 0;
                  const wooVarImg =
                    v.image?.src && typeof v.image.src === "string" && v.image.src.trim() !== ""
                      ? [v.image.src]
                      : null;
                  const varImages =
                    wooVarImg ||
                    (finalImgUrls.length > 0 ? finalImgUrls : existingProdImgMap.get(v.id) || []);

                  batchProductsToUpsert.push({
                    tienda_id: tiendaId,
                    id_woo: v.id,
                    nombre: `${p.name} - ${(v.attributes || []).map((a: any) => a.option).join(" / ")}`.trim(),
                    descripcion: v.description || finalDesc,
                    precio: varPrice,
                    stock: varStock,
                    image_path: varImages,
                    categoria_id_woo: catIds,
                    sku: v.sku || null,
                    parent_id_woo: p.id,
                    es_variacion: true,
                    es_variable: false,
                    activo: true,
                    atributos: v.attributes || [],
                  });
                  totalVariations++;
                }
              }
            } catch (varErr: any) {
              log(`⚠️ Error variaciones producto ${p.id}: ${varErr.message}`);
            }
          }
        }

        const chunkSize = 50;
        for (let i = 0; i < batchProductsToUpsert.length; i += chunkSize) {
          const chunk = batchProductsToUpsert.slice(i, i + chunkSize);
          const { error: prodUpsertErr } = await supabase
            .from("productos")
            .upsert(chunk, { onConflict: "id_woo" });
          if (prodUpsertErr) {
            log(`⚠️ Error upsert productos lote ${i}: ${prodUpsertErr.message}`);
          }
        }

        const totalPages = parseInt(prodRes.headers.get("x-wp-totalpages") || "1", 10);
        if (page >= totalPages) {
          hasMore = false;
        } else {
          page++;
        }
      }

      resultSummary.products_synced = totalProducts;
      resultSummary.variations_synced = totalVariations;
    }

    // ==========================================
    // 3. SINCRONIZACIÓN DE PEDIDOS Y MOVIMIENTOS
    // ==========================================
    if (target === "all" || target === "orders") {
      const { data: dbUsers } = await supabase.from("usuarios").select("id, email");
      const userMap = new Map<string, string>();
      (dbUsers || []).forEach((u: any) => {
        if (u.email) userMap.set(u.email.toLowerCase().trim(), u.id);
      });

      const { data: dbProducts } = await supabase
        .from("productos")
        .select("id, id_woo, stock, nombre")
        .eq("tienda_id", tiendaId);
      const prodMap = new Map<number, { id: string; stock: number; nombre: string }>();
      (dbProducts || []).forEach((p: any) => {
        if (p.id_woo) {
          prodMap.set(p.id_woo, {
            id: p.id,
            stock: typeof p.stock === "number" ? p.stock : 0,
            nombre: p.nombre || "",
          });
        }
      });

      // Normalizar llaves de deduplicación de inventory_logs (corrige duplicación de stock)
      const { data: existingLogs } = await supabase
        .from("inventory_logs")
        .select("notas")
        .eq("tienda_id", tiendaId)
        .eq("tipo_operacion", "venta_woo");
      const existingLogKeys = new Set<string>();
      (existingLogs || []).forEach((l: any) => {
        if (l.notas) existingLogKeys.add(extractNoteKey(String(l.notas)));
      });

      const { data: allExistingItems } = await supabase
        .from("pedido_items")
        .select("pedido_id, product_id")
        .eq("tienda_id", tiendaId);
      const existingItemsSet = new Set<string>();
      (allExistingItems || []).forEach((it: any) => {
        if (it.pedido_id && it.product_id) {
          existingItemsSet.add(`${it.pedido_id}_${it.product_id}`);
        }
      });

      let orderPage = 1;
      let hasMoreOrders = true;
      let totalOrders = 0;
      let movementsCreated = 0;

      const itemsToInsert: any[] = [];
      const logsToInsert: any[] = [];
      const updatedStockMap = new Map<string, number>();

      while (hasMoreOrders) {
        const ordersRes = await fetch(
          `${wooBaseUrl}/orders?per_page=100&page=${orderPage}`,
          { headers: wooHeaders },
        );
        if (!ordersRes.ok) {
          log(`❌ Error pedidos página ${orderPage}: ${ordersRes.status}`);
          break;
        }
        const orders: any[] = await ordersRes.json();
        if (!orders || orders.length === 0) break;

        const totalPages = parseInt(ordersRes.headers.get("x-wp-totalpages") || "1", 10);

        const pageOrderPayloads: any[] = [];
        const orderMetaMap = new Map<
          number,
          { order: any; customerName: string; mappedStatus: string; orderDate: string; assignedUserId: string | null }
        >();

        for (const o of orders) {
          const clientEmail = o.billing?.email?.toLowerCase()?.trim() || "";
          const customerName =
            `${o.billing?.first_name || "Cliente"} ${o.billing?.last_name || ""}`.trim();
          const assignedUserId = userMap.get(clientEmail) || null;
          const mappedStatus = mapWooStatus(o.status);
          const totalPrice = parseFloat(o.total || "0") || 0;
          const orderDate = parseWooDate(o.date_created_gmt, o.date_created);
          const isPaid = mappedStatus === "completado" || mappedStatus === "procesando";

          const shippingInfo = o.shipping?.address_1
            ? {
                direccion: `${o.shipping.address_1}, ${o.shipping.city || ""}`.trim(),
                nombre: `${o.shipping.first_name || ""} ${o.shipping.last_name || ""}`.trim(),
                telefono: o.shipping.phone || o.billing?.phone || "",
              }
            : {
                direccion: o.billing?.address_1 || "Entrega en tienda",
                nombre: customerName,
                telefono: o.billing?.phone || "",
              };

          const paymentInfo = {
            tipo: o.payment_method_title || o.payment_method || "WooCommerce",
            email: o.billing?.email || "",
            nombre: customerName,
            referencia: o.transaction_id || `WooCommerce #${o.id}`,
            fecha_registro: orderDate,
            numeroTelefono: o.billing?.phone || "",
            currency: o.currency || "USD",
            payment_method: o.payment_method || "",
          };

          const orderPayload: any = {
            tienda_id: tiendaId,
            id_woo: o.id,
            pedido_nombre: `Order #${o.id}`,
            nombre_cliente: customerName,
            email_cliente: o.billing?.email || null,
            telefono_cliente: o.billing?.phone || null,
            total_price: totalPrice,
            status: mappedStatus,
            created_at: orderDate,
            shipping_address: shippingInfo,
            datos_pago: paymentInfo,
            saldo_pendiente: isPaid ? 0.0 : totalPrice,
            paid_amount_usd: isPaid ? totalPrice : 0.0,
          };
          if (assignedUserId) {
            orderPayload.cliente_id = assignedUserId;
          }

          pageOrderPayloads.push(orderPayload);
          orderMetaMap.set(o.id, {
            order: o,
            customerName,
            mappedStatus,
            orderDate,
            assignedUserId,
          });
        }

        const { data: upsertedOrders, error: upsertErr } = await supabase
          .from("pedidos")
          .upsert(pageOrderPayloads, { onConflict: "id_woo" })
          .select("id, id_woo");

        if (upsertErr) {
          log(`⚠️ Error upserting pedidos página ${orderPage}: ${upsertErr.message}`);
        } else {
          const dbOrderMap = new Map<number, string>();
          for (const uo of upsertedOrders || []) {
            if (uo.id_woo && uo.id) dbOrderMap.set(uo.id_woo, uo.id);
          }
          totalOrders += (upsertedOrders || []).length;

          for (const [wooId, meta] of orderMetaMap.entries()) {
            const dbOrderId = dbOrderMap.get(wooId);
            if (!dbOrderId) continue;

            const { order: o, customerName, mappedStatus, orderDate, assignedUserId } = meta;
            const lineItems = o.line_items || [];
            const isPaidOrActive =
              mappedStatus === "completado" ||
              mappedStatus === "procesando" ||
              mappedStatus === "en_espera" ||
              mappedStatus === "pendiente";

            for (const item of lineItems) {
              const targetWooId =
                item.variation_id && item.variation_id > 0
                  ? item.variation_id
                  : item.product_id;
              const matchedProduct =
                prodMap.get(targetWooId) ||
                (item.product_id ? prodMap.get(item.product_id) : undefined);

              if (matchedProduct) {
                const itemPrice = parseFloat(item.price || item.total || "0") || 0;
                const itemQty = item.quantity || 1;
                const itemKey = `${dbOrderId}_${matchedProduct.id}`;

                if (!existingItemsSet.has(itemKey)) {
                  itemsToInsert.push({
                    tienda_id: tiendaId,
                    pedido_id: dbOrderId,
                    product_id: matchedProduct.id,
                    quantity: itemQty,
                    price_at_purchase: itemPrice,
                  });
                  existingItemsSet.add(itemKey);
                }

                const uniqueNoteKey = `Venta Woo #${o.id} - Item #${item.id}`;
                if (isPaidOrActive && !existingLogKeys.has(uniqueNoteKey)) {
                  const logEntry: any = {
                    tienda_id: tiendaId,
                    producto_id: matchedProduct.id,
                    cantidad: -itemQty,
                    tipo_operacion: "venta_woo",
                    notas: `${uniqueNoteKey} (${customerName} - ${matchedProduct.nombre})`,
                    created_at: orderDate,
                  };
                  if (assignedUserId) logEntry.usuario_id = assignedUserId;

                  logsToInsert.push(logEntry);
                  existingLogKeys.add(uniqueNoteKey);
                  movementsCreated++;

                  const currentStock = updatedStockMap.has(matchedProduct.id)
                    ? updatedStockMap.get(matchedProduct.id)!
                    : matchedProduct.stock;
                  const newStock = Math.max(0, currentStock - itemQty);
                  updatedStockMap.set(matchedProduct.id, newStock);
                  matchedProduct.stock = newStock;
                }
              }
            }
          }
        }

        // Siempre avanzar página para evitar bucles infinitos ante errores parciales
        if (orderPage >= totalPages || orders.length < 100) {
          hasMoreOrders = false;
        } else {
          orderPage++;
        }
      }

      for (let i = 0; i < itemsToInsert.length; i += 100) {
        await supabase.from("pedido_items").insert(itemsToInsert.slice(i, i + 100));
      }
      for (let i = 0; i < logsToInsert.length; i += 100) {
        await supabase.from("inventory_logs").insert(logsToInsert.slice(i, i + 100));
      }
      for (const [prodId, newStock] of updatedStockMap.entries()) {
        await supabase
          .from("productos")
          .update({ stock: newStock })
          .eq("id", prodId)
          .eq("tienda_id", tiendaId);
      }

      resultSummary.orders_synced = totalOrders;
      resultSummary.movements_created = movementsCreated;
    }

    const durationSecs = parseFloat(((Date.now() - startTime) / 1000).toFixed(2));
    return new Response(
      JSON.stringify({
        success: true,
        duration_seconds: durationSecs,
        summary: resultSummary,
        logs,
      }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
        status: 200,
      },
    );
  } catch (err: any) {
    log(`🔥 Error fatal en sync-woocommerce: ${err?.message || err}`);
    return new Response(
      JSON.stringify({
        success: false,
        error: err?.message || "Error sincronizando WooCommerce",
        logs,
      }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
        status: 500,
      },
    );
  }
});
