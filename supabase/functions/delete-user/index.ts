import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders, status: 204 });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
      return new Response(
        JSON.stringify({ error: "No autorizado" }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 401,
        },
      );
    }

    const supabaseAdmin = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    );

    const jwt = authHeader.replace("Bearer ", "").trim();
    const {
      data: { user: caller },
      error: authError,
    } = await supabaseAdmin.auth.getUser(jwt);
    if (authError || !caller) {
      return new Response(
        JSON.stringify({ error: "Token inválido" }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 401,
        },
      );
    }

    const body = await req.json().catch(() => ({}));
    const userId = String(body?.user_id || caller.id).trim();
    if (caller.id !== userId) {
      return new Response(
        JSON.stringify({ error: "Prohibido: no puedes eliminar otra cuenta" }),
        {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
          status: 403,
        },
      );
    }

    console.log(`Iniciando proceso de eliminación para: ${userId}`);

    // Verificar si el usuario posee tiendas activas para evitar errores FK inesperados
    const { data: ownedStores } = await supabaseAdmin
      .from("tiendas")
      .select("id")
      .eq("dueno_id", userId)
      .eq("activa", true);

    if (ownedStores && ownedStores.length > 0) {
      await supabaseAdmin
        .from("tiendas")
        .update({ activa: false })
        .eq("dueno_id", userId);
    }

    // 1. Anonimizar pedidos históricos preservando contabilidad de la tienda
    const { error: updateOrdersErr } = await supabaseAdmin
      .from("pedidos")
      .update({
        cliente_id: null,
        nombre_cliente: "Usuario eliminado",
        email_cliente: null,
        telefono_cliente: null,
      })
      .eq("cliente_id", userId)
      .neq("status", "carrito");

    if (updateOrdersErr) throw updateOrdersErr;

    // 2. Eliminar carritos temporales del usuario
    const { error: deleteCartErr } = await supabaseAdmin
      .from("pedidos")
      .delete()
      .eq("cliente_id", userId)
      .eq("status", "carrito");

    if (deleteCartErr) throw deleteCartErr;

    // 3. Limpiar membresías y notificaciones del usuario
    await supabaseAdmin
      .from("tienda_miembros")
      .delete()
      .eq("usuario_id", userId);
    await supabaseAdmin
      .from("notificaciones_usuario")
      .delete()
      .eq("user_id", userId);

    // 4. Eliminar perfil en public.usuarios
    const { error: deleteProfileError } = await supabaseAdmin
      .from("usuarios")
      .delete()
      .eq("id", userId);

    if (deleteProfileError) throw deleteProfileError;

    // 5. Eliminar cuenta en auth.users
    const { error: deleteAuthError } =
      await supabaseAdmin.auth.admin.deleteUser(userId);

    if (deleteAuthError) throw deleteAuthError;

    return new Response(
      JSON.stringify({
        message: "Usuario eliminado y datos preservados correctamente",
      }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
        status: 200,
      },
    );
  } catch (error: any) {
    return new Response(
      JSON.stringify({ error: error?.message || "Error eliminando usuario" }),
      {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
        status: 400,
      },
    );
  }
});