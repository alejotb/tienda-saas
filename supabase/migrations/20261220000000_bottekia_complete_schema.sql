-- ============================================================================
-- BOTTEKIA (tienda-saas) — Migración Maestra de Esquema, RLS, Triggers y RPCs
-- Proyecto Supabase: oxklenzljlffrlyoavag
-- Idempotente: segura para ejecutar en el SQL Editor de Supabase
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. ESQUEMA PRIVADO PARA FUNCIONES AUXILIARES DE RLS (no expuesto en Data API)
-- ----------------------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC;
GRANT USAGE ON SCHEMA private TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 2. COMPLETAR COLUMNAS EN TABLAS EXISTENTES
-- ----------------------------------------------------------------------------

-- 2.1 tiendas
ALTER TABLE public.tiendas
  ADD COLUMN IF NOT EXISTS dominio_personalizado TEXT,
  ADD COLUMN IF NOT EXISTS estado_dominio TEXT NOT NULL DEFAULT 'no_configurado',
  ADD COLUMN IF NOT EXISTS whatsapp_activo BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS whatsapp_confirmado BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS permite_apartados BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS woo_habilitado BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS shopify_habilitado BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS mostrar_anuncios BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS config_apariencia JSONB NOT NULL DEFAULT '{"layout":"clasico","mostrar_banner":true,"mostrar_categorias":true,"mostrar_whatsapp":true}'::jsonb,
  ADD COLUMN IF NOT EXISTS reglas_envio JSONB NOT NULL DEFAULT '{}'::jsonb;

CREATE UNIQUE INDEX IF NOT EXISTS idx_tiendas_slug_lower
  ON public.tiendas (lower(slug));

CREATE UNIQUE INDEX IF NOT EXISTS idx_tiendas_dominio_lower
  ON public.tiendas (lower(dominio_personalizado))
  WHERE dominio_personalizado IS NOT NULL AND btrim(dominio_personalizado) <> '';

CREATE INDEX IF NOT EXISTS idx_tiendas_dueno_id ON public.tiendas (dueno_id);

-- 2.2 usuarios
ALTER TABLE public.usuarios
  ADD COLUMN IF NOT EXISTS photo_path TEXT,
  ADD COLUMN IF NOT EXISTS datos_direccion JSONB NOT NULL DEFAULT '[]'::jsonb,
  ADD COLUMN IF NOT EXISTS favorite_items UUID[] NOT NULL DEFAULT '{}'::uuid[],
  ADD COLUMN IF NOT EXISTS bio TEXT;

CREATE INDEX IF NOT EXISTS idx_usuarios_tienda_id ON public.usuarios (tienda_id);
CREATE INDEX IF NOT EXISTS idx_usuarios_email_lower ON public.usuarios (lower(email));

-- 2.3 categorias
ALTER TABLE public.categorias
  ADD COLUMN IF NOT EXISTS photo_path TEXT,
  ADD COLUMN IF NOT EXISTS destacada BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS slug TEXT,
  ADD COLUMN IF NOT EXISTS id_woo BIGINT;

CREATE INDEX IF NOT EXISTS idx_categorias_tienda_id ON public.categorias (tienda_id);
CREATE INDEX IF NOT EXISTS idx_categorias_parent_id ON public.categorias (parent_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_categorias_tienda_id_woo
  ON public.categorias (tienda_id, id_woo)
  WHERE id_woo IS NOT NULL;

-- 2.4 productos
ALTER TABLE public.productos
  ADD COLUMN IF NOT EXISTS stock_reservado INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS id_woo BIGINT,
  ADD COLUMN IF NOT EXISTS es_variable BOOLEAN NOT NULL DEFAULT false;

CREATE INDEX IF NOT EXISTS idx_productos_tienda_id ON public.productos (tienda_id);
CREATE INDEX IF NOT EXISTS idx_productos_tienda_activo ON public.productos (tienda_id, activo, es_variacion);
CREATE INDEX IF NOT EXISTS idx_productos_codigo_barras ON public.productos (tienda_id, codigo_barras) WHERE codigo_barras IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_productos_tienda_id_woo
  ON public.productos (tienda_id, id_woo)
  WHERE id_woo IS NOT NULL;

-- 2.5 pedidos
ALTER TABLE public.pedidos
  ADD COLUMN IF NOT EXISTS pedido_nombre TEXT,
  ADD COLUMN IF NOT EXISTS saldo_pendiente NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
  ADD COLUMN IF NOT EXISTS paid_amount_usd NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
  ADD COLUMN IF NOT EXISTS fecha_expiracion TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS tax NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
  ADD COLUMN IF NOT EXISTS id_woo BIGINT;

CREATE INDEX IF NOT EXISTS idx_pedidos_tienda_id ON public.pedidos (tienda_id);
CREATE INDEX IF NOT EXISTS idx_pedidos_cliente_id ON public.pedidos (cliente_id);
CREATE INDEX IF NOT EXISTS idx_pedidos_tienda_status ON public.pedidos (tienda_id, status, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS idx_pedidos_tienda_id_woo
  ON public.pedidos (tienda_id, id_woo)
  WHERE id_woo IS NOT NULL;

-- 2.6 índices en tablas existentes adicionales
CREATE INDEX IF NOT EXISTS idx_inventory_logs_tienda_created ON public.inventory_logs (tienda_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_inventory_logs_producto_id ON public.inventory_logs (producto_id);
CREATE INDEX IF NOT EXISTS idx_reglas_descuento_tienda ON public.reglas_descuento (tienda_id, activo);
CREATE INDEX IF NOT EXISTS idx_tienda_integraciones_tienda ON public.tienda_integraciones (tienda_id, tipo);

-- ----------------------------------------------------------------------------
-- 3. CREAR TABLAS FALTANTES (MULTI-TENANT CON CLAVES FORÁNEAS E ÍNDICES)
-- ----------------------------------------------------------------------------

-- 3.1 pedido_items
CREATE TABLE IF NOT EXISTS public.pedido_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tienda_id UUID NOT NULL REFERENCES public.tiendas(id) ON DELETE CASCADE,
  pedido_id UUID NOT NULL REFERENCES public.pedidos(id) ON DELETE CASCADE,
  product_id UUID NOT NULL REFERENCES public.productos(id) ON DELETE RESTRICT,
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  price_at_purchase NUMERIC(10, 2) NOT NULL CHECK (price_at_purchase >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_pedido_items_pedido_id ON public.pedido_items (pedido_id);
CREATE INDEX IF NOT EXISTS idx_pedido_items_tienda_id ON public.pedido_items (tienda_id);
CREATE INDEX IF NOT EXISTS idx_pedido_items_product_id ON public.pedido_items (product_id);

-- 3.2 pagos
CREATE TABLE IF NOT EXISTS public.pagos (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tienda_id UUID NOT NULL REFERENCES public.tiendas(id) ON DELETE CASCADE,
  pedido_id UUID NOT NULL REFERENCES public.pedidos(id) ON DELETE CASCADE,
  monto NUMERIC(12, 2) NOT NULL CHECK (monto >= 0),
  moneda TEXT NOT NULL DEFAULT 'USD',
  estado TEXT NOT NULL DEFAULT 'pendiente' CHECK (estado IN ('pendiente', 'pendiente_revision', 'confirmado', 'aprobado', 'con_error', 'rechazado')),
  tipo TEXT,
  referencia TEXT,
  comprobante_url TEXT,
  ai_data JSONB,
  nombre_emisor TEXT,
  email_emisor TEXT,
  telefono_emisor TEXT,
  banco_emisor TEXT,
  banco_receptor TEXT,
  amount_ves NUMERIC(14, 2) DEFAULT 0.00,
  exchange_rate_applied NUMERIC(12, 4) DEFAULT 0.0000,
  amount_usd_calculated NUMERIC(10, 2) DEFAULT 0.00,
  fecha_pago TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_pagos_pedido_id ON public.pagos (pedido_id);
CREATE INDEX IF NOT EXISTS idx_pagos_tienda_estado ON public.pagos (tienda_id, estado, created_at DESC);

-- 3.3 notificaciones_base y notificaciones_usuario
CREATE TABLE IF NOT EXISTS public.notificaciones_base (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tienda_id UUID REFERENCES public.tiendas(id) ON DELETE CASCADE,
  titulo TEXT NOT NULL,
  mensaje TEXT NOT NULL,
  tipo TEXT NOT NULL DEFAULT 'sistema',
  link TEXT,
  metadata_accion JSONB DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE TABLE IF NOT EXISTS public.notificaciones_usuario (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  notification_id UUID NOT NULL REFERENCES public.notificaciones_base(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.usuarios(id) ON DELETE CASCADE,
  leido BOOLEAN NOT NULL DEFAULT false,
  fecha_lectura TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_notif_usuario_user_leido ON public.notificaciones_usuario (user_id, leido, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notif_usuario_notif_id ON public.notificaciones_usuario (notification_id);

-- 3.4 agencias_envio (catálogo público de couriers)
CREATE TABLE IF NOT EXISTS public.agencias_envio (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  empresa TEXT,
  estado TEXT,
  nombre_agencia TEXT NOT NULL,
  codigo_agencia TEXT,
  direccion TEXT,
  telefonos TEXT,
  gps TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_agencias_envio_empresa_estado ON public.agencias_envio (empresa, estado);

-- 3.5 tienda_metodos_pago (datos bancarios/pago privados configurados por cada tienda)
CREATE TABLE IF NOT EXISTS public.tienda_metodos_pago (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tienda_id UUID NOT NULL REFERENCES public.tiendas(id) ON DELETE CASCADE,
  tipo TEXT NOT NULL CHECK (tipo IN ('pago_movil', 'transferencia', 'zelle', 'binance', 'paypal', 'zinli', 'efectivo', 'otro')),
  etiqueta TEXT NOT NULL,
  titular TEXT,
  cedula_rif TEXT,
  banco TEXT,
  telefono TEXT,
  correo_wallet TEXT,
  numero_cuenta TEXT,
  instrucciones TEXT,
  visible_publicamente BOOLEAN NOT NULL DEFAULT true,
  activo BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_tienda_metodos_pago_tienda ON public.tienda_metodos_pago (tienda_id, activo);

-- 3.6 tienda_miembros y tienda_invitaciones (RBAC multi-usuario: máximo 2 administradores)
CREATE TABLE IF NOT EXISTS public.tienda_miembros (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tienda_id UUID NOT NULL REFERENCES public.tiendas(id) ON DELETE CASCADE,
  usuario_id UUID NOT NULL REFERENCES public.usuarios(id) ON DELETE CASCADE,
  rol_etiqueta TEXT NOT NULL DEFAULT 'cajero' CHECK (rol_etiqueta IN ('administrador', 'cajero', 'inventario', 'despachador', 'personalizado')),
  permisos JSONB NOT NULL DEFAULT '{
    "confirmar_pagos": false,
    "gestionar_despachos": false,
    "gestionar_productos": false,
    "ver_metricas": false,
    "gestionar_pagos_config": false,
    "gestionar_equipo": false,
    "configurar_tienda": false
  }'::jsonb,
  activo BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  UNIQUE (tienda_id, usuario_id)
);

CREATE INDEX IF NOT EXISTS idx_tienda_miembros_tienda ON public.tienda_miembros (tienda_id, activo);
CREATE INDEX IF NOT EXISTS idx_tienda_miembros_usuario ON public.tienda_miembros (usuario_id, activo);

CREATE TABLE IF NOT EXISTS public.tienda_invitaciones (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tienda_id UUID NOT NULL REFERENCES public.tiendas(id) ON DELETE CASCADE,
  email_invitado TEXT NOT NULL,
  rol_etiqueta TEXT NOT NULL DEFAULT 'cajero' CHECK (rol_etiqueta IN ('administrador', 'cajero', 'inventario', 'despachador', 'personalizado')),
  permisos JSONB NOT NULL DEFAULT '{}'::jsonb,
  token TEXT NOT NULL DEFAULT encode(gen_random_bytes(24), 'hex') UNIQUE,
  estado TEXT NOT NULL DEFAULT 'pendiente' CHECK (estado IN ('pendiente', 'aceptada', 'rechazada', 'revocada')),
  invitado_por UUID NOT NULL REFERENCES public.usuarios(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_tienda_invitaciones_email ON public.tienda_invitaciones (lower(email_invitado), estado);
CREATE INDEX IF NOT EXISTS idx_tienda_invitaciones_tienda ON public.tienda_invitaciones (tienda_id, estado);

-- 3.7 solicitudes_dominio (servicio asistido de registro o conexión de dominio propio)
CREATE TABLE IF NOT EXISTS public.solicitudes_dominio (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tienda_id UUID NOT NULL REFERENCES public.tiendas(id) ON DELETE CASCADE,
  solicitante_id UUID NOT NULL REFERENCES public.usuarios(id) ON DELETE CASCADE,
  dominio_solicitado TEXT NOT NULL,
  modalidad TEXT NOT NULL CHECK (modalidad IN ('comprar_asistido', 'conectar_propio')),
  estado TEXT NOT NULL DEFAULT 'pendiente_cotizacion' CHECK (estado IN ('pendiente_cotizacion', 'cotizado', 'pagado', 'en_configuracion', 'activo', 'rechazado', 'cancelado')),
  precio_cotizado_usd NUMERIC(10, 2),
  notas_usuario TEXT,
  notas_admin TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

CREATE INDEX IF NOT EXISTS idx_solicitudes_dominio_tienda ON public.solicitudes_dominio (tienda_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_solicitudes_dominio_estado ON public.solicitudes_dominio (estado);

-- 3.8 ia_config_cache (caché de modelos de IA vigentes autodescubiertos por Edge Functions)
CREATE TABLE IF NOT EXISTS public.ia_config_cache (
  proveedor TEXT PRIMARY KEY,
  modelos_activos JSONB NOT NULL DEFAULT '[]'::jsonb,
  actualizado_en TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now())
);

-- ----------------------------------------------------------------------------
-- 4. PERMISOS BASE DE TABLAS PARA DATA API (protegidos por RLS abajo)
-- ----------------------------------------------------------------------------
GRANT SELECT ON public.agencias_envio TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.pedido_items TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.pagos TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.notificaciones_base TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.notificaciones_usuario TO authenticated;
GRANT SELECT ON public.tienda_metodos_pago TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.tienda_metodos_pago TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.tienda_miembros TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.tienda_invitaciones TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.solicitudes_dominio TO authenticated;
REVOKE ALL ON public.ia_config_cache FROM anon, authenticated;

-- ----------------------------------------------------------------------------
-- 5. PROMOCIÓN DE SUPER ADMINISTRADORES OFICIALES DE BOTTEKIA
-- ----------------------------------------------------------------------------
INSERT INTO public.usuarios (id, email, nombre_completo, rol)
SELECT
  au.id,
  au.email,
  COALESCE(au.raw_user_meta_data ->> 'full_name', au.raw_user_meta_data ->> 'name', split_part(au.email, '@', 1)),
  'super_admin'
FROM auth.users au
WHERE lower(au.email) IN ('aplicacion.ventas1992@gmail.com', 'alejo.tbarillas@gmail.com')
ON CONFLICT (id) DO UPDATE SET rol = 'super_admin';

UPDATE public.usuarios
SET rol = 'super_admin'
WHERE lower(email) IN ('aplicacion.ventas1992@gmail.com', 'alejo.tbarillas@gmail.com');

-- ----------------------------------------------------------------------------
-- 6. FUNCIONES PRIVADAS DE AUTORIZACIÓN (SECURITY DEFINER EN ESQUEMA private)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.is_super_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.usuarios
    WHERE id = (SELECT auth.uid())
      AND rol = 'super_admin'
  );
$$;

CREATE OR REPLACE FUNCTION private.is_store_owner(p_tienda_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.tiendas
    WHERE id = p_tienda_id
      AND dueno_id = (SELECT auth.uid())
  );
$$;

CREATE OR REPLACE FUNCTION private.has_store_permission(p_tienda_id UUID, p_permiso TEXT)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT
    private.is_super_admin()
    OR private.is_store_owner(p_tienda_id)
    OR EXISTS (
      SELECT 1
      FROM public.tienda_miembros tm
      WHERE tm.tienda_id = p_tienda_id
        AND tm.usuario_id = (SELECT auth.uid())
        AND tm.activo = true
        AND (
          tm.rol_etiqueta = 'administrador'
          OR COALESCE((tm.permisos ->> p_permiso)::boolean, false) = true
        )
    );
$$;

REVOKE ALL ON FUNCTION private.is_super_admin() FROM PUBLIC;
REVOKE ALL ON FUNCTION private.is_store_owner(UUID) FROM PUBLIC;
REVOKE ALL ON FUNCTION private.has_store_permission(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.is_super_admin() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION private.is_store_owner(UUID) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION private.has_store_permission(UUID, TEXT) TO anon, authenticated;

-- ----------------------------------------------------------------------------
-- 7. TRIGGERS DE SEGURIDAD, CUOTAS, EQUIPO Y NOTIFICACIONES AUTOMÁTICAS
-- ----------------------------------------------------------------------------

-- 7.1 Proteger rol en usuarios + asignar super_admin a correos oficiales + auto-vincular invitaciones pendientes
CREATE OR REPLACE FUNCTION public.guard_usuarios_insert_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_jwt_role TEXT := COALESCE(current_setting('request.jwt.claim.role', true), '');
  v_is_privileged BOOLEAN;
BEGIN
  v_is_privileged :=
    v_jwt_role = 'service_role'
    OR (v_jwt_role = '' AND session_user IN ('postgres', 'supabase_admin'))
    OR COALESCE(current_setting('app.bypass_role_guard', true), '') = 'on'
    OR private.is_super_admin();

  IF TG_OP = 'INSERT' THEN
    IF lower(NEW.email) IN ('aplicacion.ventas1992@gmail.com', 'alejo.tbarillas@gmail.com') THEN
      NEW.rol := 'super_admin';
    ELSIF NOT v_is_privileged THEN
      NEW.rol := 'cliente';
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF NOT v_is_privileged AND NEW.rol IS DISTINCT FROM OLD.rol THEN
      RAISE EXCEPTION 'No tienes permiso para modificar el rol del usuario';
    END IF;
    RETURN NEW;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_usuarios_insert_update ON public.usuarios;
CREATE TRIGGER trg_guard_usuarios_insert_update
  BEFORE INSERT OR UPDATE ON public.usuarios
  FOR EACH ROW EXECUTE FUNCTION public.guard_usuarios_insert_update();

-- 7.2 Auto-aceptar invitaciones de equipo pendientes cuando el invitado crea su cuenta
CREATE OR REPLACE FUNCTION public.auto_link_pending_store_invitations()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_inv RECORD;
BEGIN
  FOR v_inv IN
    SELECT * FROM public.tienda_invitaciones
    WHERE lower(email_invitado) = lower(NEW.email)
      AND estado = 'pendiente'
  LOOP
    INSERT INTO public.tienda_miembros (tienda_id, usuario_id, rol_etiqueta, permisos, activo)
    VALUES (v_inv.tienda_id, NEW.id, v_inv.rol_etiqueta, v_inv.permisos, true)
    ON CONFLICT (tienda_id, usuario_id) DO NOTHING;

    UPDATE public.tienda_invitaciones
    SET estado = 'aceptada'
    WHERE id = v_inv.id;
  END LOOP;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_auto_link_invitations ON public.usuarios;
CREATE TRIGGER trg_auto_link_invitations
  AFTER INSERT ON public.usuarios
  FOR EACH ROW EXECUTE FUNCTION public.auto_link_pending_store_invitations();

-- 7.3 Bloquear cambio de plan desde el cliente + limitar tiendas en Plan Free
CREATE OR REPLACE FUNCTION public.guard_tiendas_rules()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_jwt_role TEXT := COALESCE(current_setting('request.jwt.claim.role', true), '');
  v_is_privileged BOOLEAN;
  v_store_count INTEGER;
  v_has_pro BOOLEAN;
BEGIN
  v_is_privileged :=
    v_jwt_role = 'service_role'
    OR (v_jwt_role = '' AND session_user IN ('postgres', 'supabase_admin'))
    OR private.is_super_admin();

  IF TG_OP = 'INSERT' THEN
    IF NOT v_is_privileged THEN
      NEW.plan := 'free';
      NEW.mostrar_anuncios := true;
      SELECT count(*), COALESCE(bool_or(plan IN ('pro', 'premium')), false)
      INTO v_store_count, v_has_pro
      FROM public.tiendas
      WHERE dueno_id = NEW.dueno_id;

      IF NOT v_has_pro AND v_store_count >= 2 THEN
        RAISE EXCEPTION 'Límite del plan gratuito alcanzado (máximo 2 tiendas). Actualiza a Plan Pro para crear más.';
      END IF;
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'UPDATE' THEN
    IF NOT v_is_privileged THEN
      IF NEW.plan IS DISTINCT FROM OLD.plan THEN
        RAISE EXCEPTION 'El plan de suscripción solo puede actualizarse tras verificar el pago.';
      END IF;
      IF NEW.mostrar_anuncios IS DISTINCT FROM OLD.mostrar_anuncios AND OLD.plan = 'free' THEN
        NEW.mostrar_anuncios := true;
      END IF;
    END IF;
    RETURN NEW;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_tiendas_rules ON public.tiendas;
CREATE TRIGGER trg_guard_tiendas_rules
  BEFORE INSERT OR UPDATE ON public.tiendas
  FOR EACH ROW EXECUTE FUNCTION public.guard_tiendas_rules();

-- 7.4 Promover automáticamente al creador de una tienda a dueno_tienda (sin romper super_admin)
CREATE OR REPLACE FUNCTION public.promote_store_owner()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  PERFORM set_config('app.bypass_role_guard', 'on', true);
  UPDATE public.usuarios
  SET
    rol = CASE WHEN rol = 'super_admin' THEN 'super_admin' ELSE 'dueno_tienda' END,
    tienda_id = COALESCE(tienda_id, NEW.id)
  WHERE id = NEW.dueno_id;
  PERFORM set_config('app.bypass_role_guard', 'off', true);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_promote_store_owner ON public.tiendas;
CREATE TRIGGER trg_promote_store_owner
  AFTER INSERT ON public.tiendas
  FOR EACH ROW EXECUTE FUNCTION public.promote_store_owner();

-- 7.5 Límite de 100 productos padre en Plan Free
CREATE OR REPLACE FUNCTION public.enforce_free_product_limit()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_plan TEXT;
  v_count INTEGER;
BEGIN
  IF COALESCE(NEW.es_variacion, false) = true THEN
    RETURN NEW;
  END IF;

  SELECT plan INTO v_plan FROM public.tiendas WHERE id = NEW.tienda_id;
  IF COALESCE(v_plan, 'free') = 'free' THEN
    SELECT count(*) INTO v_count
    FROM public.productos
    WHERE tienda_id = NEW.tienda_id
      AND COALESCE(es_variacion, false) = false
      AND activo = true;

    IF v_count >= 100 THEN
      RAISE EXCEPTION 'Has alcanzado el límite de 100 productos del Plan Gratuito. Actualiza a Pro para productos ilimitados.';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enforce_free_product_limit ON public.productos;
CREATE TRIGGER trg_enforce_free_product_limit
  BEFORE INSERT ON public.productos
  FOR EACH ROW EXECUTE FUNCTION public.enforce_free_product_limit();

-- 7.6 Límite de máximo 2 administradores adicionales por tienda
CREATE OR REPLACE FUNCTION public.enforce_max_store_admins()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_admin_count INTEGER;
BEGIN
  IF NEW.rol_etiqueta = 'administrador' AND NEW.activo = true THEN
    SELECT count(*) INTO v_admin_count
    FROM public.tienda_miembros
    WHERE tienda_id = NEW.tienda_id
      AND rol_etiqueta = 'administrador'
      AND activo = true
      AND id IS DISTINCT FROM NEW.id;

    IF v_admin_count >= 2 THEN
      RAISE EXCEPTION 'Cada tienda puede tener un máximo de 2 administradores adicionales.';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enforce_max_store_admins ON public.tienda_miembros;
CREATE TRIGGER trg_enforce_max_store_admins
  BEFORE INSERT OR UPDATE ON public.tienda_miembros
  FOR EACH ROW EXECUTE FUNCTION public.enforce_max_store_admins();

-- 7.7 Notificar automáticamente a todos los super_admin cuando alguien solicita un dominio
CREATE OR REPLACE FUNCTION public.notify_super_admins_domain_request()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_notif_id UUID;
  v_store_name TEXT;
BEGIN
  SELECT nombre INTO v_store_name FROM public.tiendas WHERE id = NEW.tienda_id;

  INSERT INTO public.notificaciones_base (tienda_id, titulo, mensaje, tipo, link, metadata_accion)
  VALUES (
    NEW.tienda_id,
    'Nueva solicitud de dominio propio',
    format('La tienda "%s" solicitó el dominio %s (%s).', COALESCE(v_store_name, 'Sin nombre'), NEW.dominio_solicitado, NEW.modalidad),
    'solicitud_dominio',
    '/adminDashboard',
    jsonb_build_object(
      'solicitud_id', NEW.id,
      'tienda_id', NEW.tienda_id,
      'dominio', NEW.dominio_solicitado,
      'modalidad', NEW.modalidad
    )
  )
  RETURNING id INTO v_notif_id;

  INSERT INTO public.notificaciones_usuario (notification_id, user_id, leido)
  SELECT v_notif_id, u.id, false
  FROM public.usuarios u
  WHERE u.rol = 'super_admin';

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notify_domain_request ON public.solicitudes_dominio;
CREATE TRIGGER trg_notify_domain_request
  AFTER INSERT ON public.solicitudes_dominio
  FOR EACH ROW EXECUTE FUNCTION public.notify_super_admins_domain_request();

-- ----------------------------------------------------------------------------
-- 8. POLÍTICAS RLS ESTRICTAS EN TODAS LAS TABLAS
-- ----------------------------------------------------------------------------

-- Eliminar políticas inseguras o duplicadas heredadas
DROP POLICY IF EXISTS "AllCategorias" ON public.categorias;
DROP POLICY IF EXISTS "AllPedidos" ON public.pedidos;
DROP POLICY IF EXISTS "AllProductos" ON public.productos;
DROP POLICY IF EXISTS "AllIntegraciones" ON public.tienda_integraciones;
DROP POLICY IF EXISTS "AllTiendas" ON public.tiendas;
DROP POLICY IF EXISTS "AllUsuarios" ON public.usuarios;
DROP POLICY IF EXISTS "Gestion de categorias por tienda" ON public.categorias;
DROP POLICY IF EXISTS "Gestion categorias por dueno" ON public.categorias;
DROP POLICY IF EXISTS "Lectura categorias publica" ON public.categorias;
DROP POLICY IF EXISTS "Permitir lectura de categorias" ON public.categorias;
DROP POLICY IF EXISTS "Gestion de productos solo dueno de tienda" ON public.productos;
DROP POLICY IF EXISTS "Lectura publica de productos" ON public.productos;
DROP POLICY IF EXISTS "Clientes pueden crear sus pedidos" ON public.pedidos;
DROP POLICY IF EXISTS "Lectura de pedidos usuario y dueno" ON public.pedidos;
DROP POLICY IF EXISTS "Solo super_admin puede crear tiendas" ON public.tiendas;
DROP POLICY IF EXISTS "Dueno puede actualizar su tienda" ON public.tiendas;
DROP POLICY IF EXISTS "Lectura publica de tiendas activas" ON public.tiendas;
DROP POLICY IF EXISTS "Usuario autenticado puede crear su tienda" ON public.tiendas;
DROP POLICY IF EXISTS "Gestion integraciones solo dueno de tienda" ON public.tienda_integraciones;
DROP POLICY IF EXISTS "Usuario lee su propio perfil" ON public.usuarios;
DROP POLICY IF EXISTS "Usuario crea su propio perfil" ON public.usuarios;
DROP POLICY IF EXISTS "Usuario actualiza su propio perfil" ON public.usuarios;

-- Habilitar RLS en absolutamente todas las tablas de public
ALTER TABLE public.categorias ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventory_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pedidos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.productos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reglas_descuento ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tienda_integraciones ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tiendas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.usuarios ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pedido_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pagos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notificaciones_base ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notificaciones_usuario ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.agencias_envio ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tienda_metodos_pago ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tienda_miembros ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tienda_invitaciones ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.solicitudes_dominio ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ia_config_cache ENABLE ROW LEVEL SECURITY;

-- 8.1 tiendas
CREATE POLICY "tiendas_select_public_or_staff" ON public.tiendas
  FOR SELECT TO anon, authenticated
  USING (
    activa = true
    OR dueno_id = (SELECT auth.uid())
    OR (SELECT private.has_store_permission(id, 'ver_metricas'))
  );

CREATE POLICY "tiendas_insert_owner" ON public.tiendas
  FOR INSERT TO authenticated
  WITH CHECK (dueno_id = (SELECT auth.uid()));

CREATE POLICY "tiendas_update_owner_or_config" ON public.tiendas
  FOR UPDATE TO authenticated
  USING ((SELECT private.has_store_permission(id, 'configurar_tienda')))
  WITH CHECK ((SELECT private.has_store_permission(id, 'configurar_tienda')));

CREATE POLICY "tiendas_delete_owner_or_super" ON public.tiendas
  FOR DELETE TO authenticated
  USING (dueno_id = (SELECT auth.uid()) OR (SELECT private.is_super_admin()));

-- 8.2 usuarios
CREATE POLICY "usuarios_select_self_or_super" ON public.usuarios
  FOR SELECT TO authenticated
  USING (id = (SELECT auth.uid()) OR (SELECT private.is_super_admin()));

CREATE POLICY "usuarios_insert_self" ON public.usuarios
  FOR INSERT TO authenticated
  WITH CHECK (id = (SELECT auth.uid()));

CREATE POLICY "usuarios_update_self_or_super" ON public.usuarios
  FOR UPDATE TO authenticated
  USING (id = (SELECT auth.uid()) OR (SELECT private.is_super_admin()))
  WITH CHECK (id = (SELECT auth.uid()) OR (SELECT private.is_super_admin()));

-- 8.3 categorias
CREATE POLICY "categorias_select_public" ON public.categorias
  FOR SELECT TO anon, authenticated
  USING (activo = true OR (SELECT private.has_store_permission(tienda_id, 'gestionar_productos')));

CREATE POLICY "categorias_manage_staff" ON public.categorias
  FOR ALL TO authenticated
  USING ((SELECT private.has_store_permission(tienda_id, 'gestionar_productos')))
  WITH CHECK ((SELECT private.has_store_permission(tienda_id, 'gestionar_productos')));

-- 8.4 productos
CREATE POLICY "productos_select_public" ON public.productos
  FOR SELECT TO anon, authenticated
  USING (activo = true OR (SELECT private.has_store_permission(tienda_id, 'gestionar_productos')));

CREATE POLICY "productos_manage_staff" ON public.productos
  FOR ALL TO authenticated
  USING ((SELECT private.has_store_permission(tienda_id, 'gestionar_productos')))
  WITH CHECK ((SELECT private.has_store_permission(tienda_id, 'gestionar_productos')));

-- 8.5 pedidos
CREATE POLICY "pedidos_select_customer_or_staff" ON public.pedidos
  FOR SELECT TO authenticated
  USING (
    cliente_id = (SELECT auth.uid())
    OR (SELECT private.has_store_permission(tienda_id, 'confirmar_pagos'))
    OR (SELECT private.has_store_permission(tienda_id, 'gestionar_despachos'))
    OR (SELECT private.has_store_permission(tienda_id, 'ver_metricas'))
  );

CREATE POLICY "pedidos_insert_customer_or_guest" ON public.pedidos
  FOR INSERT TO anon, authenticated
  WITH CHECK (
    cliente_id IS NULL OR cliente_id = (SELECT auth.uid())
  );

CREATE POLICY "pedidos_update_staff" ON public.pedidos
  FOR UPDATE TO authenticated
  USING (
    (SELECT private.has_store_permission(tienda_id, 'confirmar_pagos'))
    OR (SELECT private.has_store_permission(tienda_id, 'gestionar_despachos'))
  )
  WITH CHECK (
    (SELECT private.has_store_permission(tienda_id, 'confirmar_pagos'))
    OR (SELECT private.has_store_permission(tienda_id, 'gestionar_despachos'))
  );

-- 8.6 pedido_items
CREATE POLICY "pedido_items_select_customer_or_staff" ON public.pedido_items
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.pedidos p
      WHERE p.id = pedido_id AND p.cliente_id = (SELECT auth.uid())
    )
    OR (SELECT private.has_store_permission(tienda_id, 'confirmar_pagos'))
    OR (SELECT private.has_store_permission(tienda_id, 'gestionar_despachos'))
  );

CREATE POLICY "pedido_items_insert_own_order" ON public.pedido_items
  FOR INSERT TO anon, authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.pedidos p
      WHERE p.id = pedido_id
        AND p.tienda_id = tienda_id
        AND (p.cliente_id IS NULL OR p.cliente_id = (SELECT auth.uid()))
    )
  );

-- 8.7 pagos
CREATE POLICY "pagos_select_customer_or_cashier" ON public.pagos
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.pedidos p
      WHERE p.id = pedido_id AND p.cliente_id = (SELECT auth.uid())
    )
    OR (SELECT private.has_store_permission(tienda_id, 'confirmar_pagos'))
  );

CREATE POLICY "pagos_insert_customer_or_guest" ON public.pagos
  FOR INSERT TO anon, authenticated
  WITH CHECK (
    estado IN ('pendiente', 'pendiente_revision')
    AND EXISTS (
      SELECT 1 FROM public.pedidos p
      WHERE p.id = pedido_id
        AND p.tienda_id = tienda_id
        AND (p.cliente_id IS NULL OR p.cliente_id = (SELECT auth.uid()))
    )
  );

CREATE POLICY "pagos_update_cashier" ON public.pagos
  FOR UPDATE TO authenticated
  USING ((SELECT private.has_store_permission(tienda_id, 'confirmar_pagos')))
  WITH CHECK ((SELECT private.has_store_permission(tienda_id, 'confirmar_pagos')));

-- 8.8 tienda_integraciones (solo dueño o permiso configurar_tienda)
CREATE POLICY "integraciones_manage_owner" ON public.tienda_integraciones
  FOR ALL TO authenticated
  USING ((SELECT private.has_store_permission(tienda_id, 'configurar_tienda')))
  WITH CHECK ((SELECT private.has_store_permission(tienda_id, 'configurar_tienda')));

-- 8.9 tienda_metodos_pago (públicos visibles al cliente, privados solo en checkout/staff; edición solo dueño/admins)
CREATE POLICY "metodos_pago_select_active" ON public.tienda_metodos_pago
  FOR SELECT TO anon, authenticated
  USING (
    activo = true
    OR (SELECT private.has_store_permission(tienda_id, 'gestionar_pagos_config'))
    OR (SELECT private.has_store_permission(tienda_id, 'configurar_tienda'))
  );

CREATE POLICY "metodos_pago_manage_admins" ON public.tienda_metodos_pago
  FOR ALL TO authenticated
  USING (
    (SELECT private.has_store_permission(tienda_id, 'gestionar_pagos_config'))
    OR (SELECT private.has_store_permission(tienda_id, 'configurar_tienda'))
  )
  WITH CHECK (
    (SELECT private.has_store_permission(tienda_id, 'gestionar_pagos_config'))
    OR (SELECT private.has_store_permission(tienda_id, 'configurar_tienda'))
  );

-- 8.10 tienda_miembros y tienda_invitaciones
CREATE POLICY "miembros_select_self_or_manager" ON public.tienda_miembros
  FOR SELECT TO authenticated
  USING (
    usuario_id = (SELECT auth.uid())
    OR (SELECT private.has_store_permission(tienda_id, 'gestionar_equipo'))
  );

CREATE POLICY "miembros_manage_team" ON public.tienda_miembros
  FOR ALL TO authenticated
  USING ((SELECT private.has_store_permission(tienda_id, 'gestionar_equipo')))
  WITH CHECK ((SELECT private.has_store_permission(tienda_id, 'gestionar_equipo')));

CREATE POLICY "invitaciones_select_manager_or_invitee" ON public.tienda_invitaciones
  FOR SELECT TO authenticated
  USING (
    (SELECT private.has_store_permission(tienda_id, 'gestionar_equipo'))
    OR lower(email_invitado) = lower(COALESCE((SELECT email FROM public.usuarios WHERE id = (SELECT auth.uid())), ''))
  );

CREATE POLICY "invitaciones_manage_team" ON public.tienda_invitaciones
  FOR ALL TO authenticated
  USING ((SELECT private.has_store_permission(tienda_id, 'gestionar_equipo')))
  WITH CHECK ((SELECT private.has_store_permission(tienda_id, 'gestionar_equipo')));

-- 8.11 solicitudes_dominio
CREATE POLICY "solicitudes_dominio_select_owner_or_super" ON public.solicitudes_dominio
  FOR SELECT TO authenticated
  USING (
    solicitante_id = (SELECT auth.uid())
    OR (SELECT private.is_store_owner(tienda_id))
    OR (SELECT private.is_super_admin())
  );

CREATE POLICY "solicitudes_dominio_insert_owner" ON public.solicitudes_dominio
  FOR INSERT TO authenticated
  WITH CHECK (
    solicitante_id = (SELECT auth.uid())
    AND (SELECT private.is_store_owner(tienda_id))
  );

CREATE POLICY "solicitudes_dominio_update_super" ON public.solicitudes_dominio
  FOR UPDATE TO authenticated
  USING ((SELECT private.is_super_admin()))
  WITH CHECK ((SELECT private.is_super_admin()));

-- 8.12 notificaciones_base y notificaciones_usuario
CREATE POLICY "notif_base_select_recipient" ON public.notificaciones_base
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.notificaciones_usuario nu
      WHERE nu.notification_id = id AND nu.user_id = (SELECT auth.uid())
    )
    OR (SELECT private.is_super_admin())
  );

CREATE POLICY "notif_base_insert_authenticated" ON public.notificaciones_base
  FOR INSERT TO authenticated
  WITH CHECK (
    tienda_id IS NULL
    OR (SELECT private.has_store_permission(tienda_id, 'confirmar_pagos'))
    OR (SELECT private.has_store_permission(tienda_id, 'gestionar_equipo'))
  );

CREATE POLICY "notif_usuario_select_own" ON public.notificaciones_usuario
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid()));

CREATE POLICY "notif_usuario_update_own" ON public.notificaciones_usuario
  FOR UPDATE TO authenticated
  USING (user_id = (SELECT auth.uid()))
  WITH CHECK (user_id = (SELECT auth.uid()));

CREATE POLICY "notif_usuario_insert_staff" ON public.notificaciones_usuario
  FOR INSERT TO authenticated
  WITH CHECK (
    user_id = (SELECT auth.uid())
    OR (SELECT private.is_super_admin())
    OR EXISTS (
      SELECT 1 FROM public.notificaciones_base nb
      WHERE nb.id = notification_id
        AND nb.tienda_id IS NOT NULL
        AND (
          (SELECT private.has_store_permission(nb.tienda_id, 'confirmar_pagos'))
          OR (SELECT private.has_store_permission(nb.tienda_id, 'gestionar_equipo'))
        )
    )
  );

-- 8.13 agencias_envio (solo lectura pública)
CREATE POLICY "agencias_envio_select_public" ON public.agencias_envio
  FOR SELECT TO anon, authenticated
  USING (true);

-- ----------------------------------------------------------------------------
-- 9. RPCs TRANSACCIONALES SEGUROS (INTEGRIDAD FINANCIERA, STOCK, KPIs Y EQUIPO)
-- ----------------------------------------------------------------------------

-- 9.1 crear_pedido_seguro: calcula precios y descuenta stock 100% en el servidor
CREATE OR REPLACE FUNCTION public.crear_pedido_seguro(
  p_tienda_id UUID,
  p_items JSONB,
  p_shipping_address JSONB DEFAULT '{}'::jsonb,
  p_datos_pago JSONB DEFAULT '{}'::jsonb,
  p_nombre_cliente TEXT DEFAULT NULL,
  p_email_cliente TEXT DEFAULT NULL,
  p_telefono_cliente TEXT DEFAULT NULL,
  p_es_apartado BOOLEAN DEFAULT false,
  p_codigo_cupon TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid UUID := (SELECT auth.uid());
  v_store RECORD;
  v_item JSONB;
  v_prod RECORD;
  v_qty INTEGER;
  v_subtotal NUMERIC(10, 2) := 0;
  v_descuento NUMERIC(10, 2) := 0;
  v_total NUMERIC(10, 2) := 0;
  v_pedido_id UUID;
  v_status TEXT;
  v_cupon RECORD;
  v_has_stock_trigger BOOLEAN;
  v_pago_monto NUMERIC(12, 2);
BEGIN
  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'El pedido debe contener al menos un producto.';
  END IF;

  SELECT * INTO v_store FROM public.tiendas WHERE id = p_tienda_id AND activa = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'La tienda no existe o no está activa.';
  END IF;

  IF v_uid IS NULL AND COALESCE(v_store.permite_invitados, true) = false THEN
    RAISE EXCEPTION 'Esta tienda requiere iniciar sesión para comprar.';
  END IF;

  IF p_es_apartado AND COALESCE(v_store.permite_apartados, false) = false THEN
    RAISE EXCEPTION 'Esta tienda no tiene habilitada la opción de apartados.';
  END IF;

  -- Verificar si existe trigger apply_inventory_log_to_stock para evitar doble descuento
  SELECT EXISTS (
    SELECT 1
    FROM pg_trigger t
    JOIN pg_proc p ON t.tgfoid = p.oid
    WHERE t.tgrelid = 'public.inventory_logs'::regclass
      AND NOT t.tgisinternal
      AND p.proname = 'apply_inventory_log_to_stock'
  ) INTO v_has_stock_trigger;

  -- 1) Bloquear productos y calcular subtotal autoritativo desde BD
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items)
  LOOP
    v_qty := COALESCE((v_item ->> 'quantity')::INTEGER, 0);
    IF v_qty <= 0 THEN
      RAISE EXCEPTION 'Cantidad inválida para producto %', v_item ->> 'product_id';
    END IF;

    SELECT id, nombre, precio, stock
    INTO v_prod
    FROM public.productos
    WHERE id = (v_item ->> 'product_id')::UUID
      AND tienda_id = p_tienda_id
      AND activo = true
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Producto no encontrado o inactivo en esta tienda: %', v_item ->> 'product_id';
    END IF;

    IF v_prod.stock < v_qty THEN
      RAISE EXCEPTION 'Stock insuficiente para "%": disponible %, solicitado %', v_prod.nombre, v_prod.stock, v_qty;
    END IF;

    v_subtotal := v_subtotal + (v_prod.precio * v_qty);
  END LOOP;

  -- 2) Aplicar cupón válido de la tienda si se envió
  IF p_codigo_cupon IS NOT NULL AND btrim(p_codigo_cupon) <> '' THEN
    SELECT * INTO v_cupon
    FROM public.reglas_descuento
    WHERE tienda_id::text = p_tienda_id::text
      AND lower(codigo_cupon) = lower(btrim(p_codigo_cupon))
      AND activo = true
      AND (fecha_inicio IS NULL OR fecha_inicio <= now())
      AND (fecha_fin IS NULL OR fecha_fin >= now())
      AND (COALESCE(limite_usos, 0) = 0 OR COALESCE(usos_actuales, 0) < limite_usos)
      AND v_subtotal >= COALESCE(monto_minimo, 0)
    FOR UPDATE;

    IF FOUND THEN
      IF v_cupon.tipo_valor = 'porcentaje' THEN
        v_descuento := ROUND(v_subtotal * (v_cupon.valor / 100.0), 2);
      ELSE
        v_descuento := LEAST(v_subtotal, v_cupon.valor);
      END IF;
      UPDATE public.reglas_descuento SET usos_actuales = COALESCE(usos_actuales, 0) + 1 WHERE id = v_cupon.id;
    END IF;
  END IF;

  v_total := GREATEST(0, v_subtotal - v_descuento);
  v_status := CASE WHEN p_es_apartado THEN 'apartado' ELSE 'pendiente' END;

  -- 3) Insertar pedido (siempre inicia en pendiente/apartado; nunca 'pagado' sin verificación del vendedor)
  INSERT INTO public.pedidos (
    tienda_id, cliente_id, status, total_price, saldo_pendiente, paid_amount_usd,
    nombre_cliente, email_cliente, telefono_cliente, shipping_address, datos_pago,
    pedido_nombre, fecha_expiracion
  )
  VALUES (
    p_tienda_id,
    v_uid,
    v_status,
    v_total,
    v_total,
    0.00,
    p_nombre_cliente,
    p_email_cliente,
    p_telefono_cliente,
    p_shipping_address,
    p_datos_pago,
    'Pedido #' || substr(gen_random_uuid()::text, 1, 8),
    CASE WHEN p_es_apartado THEN now() + interval '7 days' ELSE NULL END
  )
  RETURNING id INTO v_pedido_id;

  -- 4) Insertar ítems, descontar stock una sola vez y registrar Kárdex
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items)
  LOOP
    v_qty := (v_item ->> 'quantity')::INTEGER;
    SELECT id, precio INTO v_prod
    FROM public.productos
    WHERE id = (v_item ->> 'product_id')::UUID AND tienda_id = p_tienda_id;

    INSERT INTO public.pedido_items (tienda_id, pedido_id, product_id, quantity, price_at_purchase)
    VALUES (p_tienda_id, v_pedido_id, v_prod.id, v_qty, v_prod.precio);

    INSERT INTO public.inventory_logs (producto_id, usuario_id, tienda_id, cantidad, tipo_operacion, notas)
    VALUES (
      v_prod.id,
      v_uid,
      p_tienda_id::text,
      -v_qty,
      CASE WHEN p_es_apartado THEN 'apartado' ELSE 'venta' END,
      'Pedido ' || v_pedido_id::text
    );

    IF NOT v_has_stock_trigger THEN
      UPDATE public.productos
      SET
        stock = stock - v_qty,
        stock_reservado = CASE WHEN p_es_apartado THEN stock_reservado + v_qty ELSE stock_reservado END
      WHERE id = v_prod.id;
    ELSIF p_es_apartado THEN
      UPDATE public.productos
      SET stock_reservado = stock_reservado + v_qty
      WHERE id = v_prod.id;
    END IF;
  END LOOP;

  -- 5) Registrar pago inicial en estado pendiente si vino información de pago
  v_pago_monto := COALESCE(NULLIF(p_datos_pago ->> 'monto', '')::NUMERIC, 0);
  IF v_pago_monto > 0 OR COALESCE(p_datos_pago ->> 'comprobante_url', '') <> '' THEN
    INSERT INTO public.pagos (
      tienda_id, pedido_id, monto, moneda, estado, tipo, referencia, comprobante_url,
      ai_data, nombre_emisor, email_emisor, telefono_emisor, banco_emisor,
      amount_ves, exchange_rate_applied, amount_usd_calculated
    )
    VALUES (
      p_tienda_id,
      v_pedido_id,
      v_pago_monto,
      COALESCE(NULLIF(p_datos_pago ->> 'moneda', ''), 'USD'),
      'pendiente',
      p_datos_pago ->> 'tipo',
      p_datos_pago ->> 'referencia',
      p_datos_pago ->> 'comprobante_url',
      p_datos_pago -> 'ai_data',
      COALESCE(p_datos_pago ->> 'nombre_emisor', p_nombre_cliente),
      COALESCE(p_datos_pago ->> 'email_emisor', p_email_cliente),
      COALESCE(p_datos_pago ->> 'telefono_emisor', p_telefono_cliente),
      p_datos_pago ->> 'banco_emisor',
      COALESCE(NULLIF(p_datos_pago ->> 'amount_ves', '')::NUMERIC, 0),
      COALESCE(NULLIF(p_datos_pago ->> 'exchange_rate_applied', '')::NUMERIC, 0),
      COALESCE(NULLIF(p_datos_pago ->> 'amount_usd_calculated', '')::NUMERIC, 0)
    );
  END IF;

  RETURN jsonb_build_object(
    'pedido_id', v_pedido_id,
    'subtotal', v_subtotal,
    'descuento', v_descuento,
    'total', v_total,
    'status', v_status
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.crear_pedido_seguro(UUID, JSONB, JSONB, JSONB, TEXT, TEXT, TEXT, BOOLEAN, TEXT) TO anon, authenticated;

-- 9.2 ajustar_stock_tienda: reemplaza los RPCs inexistentes (increment_stock / update_product_stock)
CREATE OR REPLACE FUNCTION public.ajustar_stock_tienda(
  p_tienda_id UUID,
  p_producto_id UUID,
  p_delta INTEGER,
  p_tipo TEXT DEFAULT 'ajuste',
  p_notas TEXT DEFAULT NULL
)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid UUID := (SELECT auth.uid());
  v_stock_actual INTEGER;
  v_nuevo_stock INTEGER;
  v_has_stock_trigger BOOLEAN;
BEGIN
  IF v_uid IS NULL OR NOT private.has_store_permission(p_tienda_id, 'gestionar_productos') THEN
    RAISE EXCEPTION 'No tienes permisos para ajustar inventario en esta tienda.';
  END IF;

  SELECT stock INTO v_stock_actual
  FROM public.productos
  WHERE id = p_producto_id AND tienda_id = p_tienda_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Producto no encontrado en esta tienda.';
  END IF;

  v_nuevo_stock := GREATEST(0, v_stock_actual + p_delta);

  SELECT EXISTS (
    SELECT 1
    FROM pg_trigger t
    JOIN pg_proc p ON t.tgfoid = p.oid
    WHERE t.tgrelid = 'public.inventory_logs'::regclass
      AND NOT t.tgisinternal
      AND p.proname = 'apply_inventory_log_to_stock'
  ) INTO v_has_stock_trigger;

  INSERT INTO public.inventory_logs (producto_id, usuario_id, tienda_id, cantidad, tipo_operacion, notas)
  VALUES (p_producto_id, v_uid, p_tienda_id::text, p_delta, COALESCE(p_tipo, 'ajuste'), p_notas);

  IF NOT v_has_stock_trigger THEN
    UPDATE public.productos SET stock = v_nuevo_stock WHERE id = p_producto_id;
  END IF;

  RETURN v_nuevo_stock;
END;
$$;

REVOKE ALL ON FUNCTION public.ajustar_stock_tienda(UUID, UUID, INTEGER, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ajustar_stock_tienda(UUID, UUID, INTEGER, TEXT, TEXT) TO authenticated;

-- 9.3 get_store_kpis: KPIs agregados en 1 sola consulta (< 1 KB de egress)
CREATE OR REPLACE FUNCTION public.get_store_kpis(p_tienda_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_productos INTEGER;
  v_stock_bajo INTEGER;
  v_pedidos_pendientes INTEGER;
  v_pedidos_confirmados INTEGER;
  v_ventas_totales NUMERIC(12, 2);
BEGIN
  IF NOT private.has_store_permission(p_tienda_id, 'ver_metricas') THEN
    RAISE EXCEPTION 'Sin permisos para consultar métricas de esta tienda.';
  END IF;

  SELECT
    count(*) FILTER (WHERE COALESCE(es_variacion, false) = false AND activo = true),
    count(*) FILTER (WHERE activo = true AND stock <= 5)
  INTO v_productos, v_stock_bajo
  FROM public.productos
  WHERE tienda_id = p_tienda_id;

  SELECT
    count(*) FILTER (WHERE status IN ('pendiente', 'pagado', 'apartado', 'pendiente_pago')),
    count(*) FILTER (WHERE status = 'confirmado'),
    COALESCE(SUM(total_price) FILTER (WHERE status IN ('confirmado', 'completado', 'pagado')), 0)
  INTO v_pedidos_pendientes, v_pedidos_confirmados, v_ventas_totales
  FROM public.pedidos
  WHERE tienda_id = p_tienda_id;

  RETURN jsonb_build_object(
    'total_productos', COALESCE(v_productos, 0),
    'stock_bajo', COALESCE(v_stock_bajo, 0),
    'pedidos_pendientes', COALESCE(v_pedidos_pendientes, 0),
    'pedidos_confirmados', COALESCE(v_pedidos_confirmados, 0),
    'ventas_totales_usd', COALESCE(v_ventas_totales, 0)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_store_kpis(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_store_kpis(UUID) TO authenticated;

-- 9.4 buscar_usuario_para_equipo: permite buscar por correo o nombre sin exponer toda la tabla usuarios
CREATE OR REPLACE FUNCTION public.buscar_usuario_para_equipo(
  p_tienda_id UUID,
  p_termino TEXT
)
RETURNS TABLE (
  id UUID,
  nombre_completo TEXT,
  email TEXT,
  photo_path TEXT
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_q TEXT := btrim(COALESCE(p_termino, ''));
BEGIN
  IF NOT private.has_store_permission(p_tienda_id, 'gestionar_equipo') THEN
    RAISE EXCEPTION 'Sin permisos para gestionar el equipo de esta tienda.';
  END IF;

  IF length(v_q) < 3 THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT u.id, u.nombre_completo, u.email, u.photo_path
  FROM public.usuarios u
  WHERE lower(u.email) = lower(v_q)
     OR u.nombre_completo ILIKE '%' || v_q || '%'
  ORDER BY (lower(u.email) = lower(v_q)) DESC, u.nombre_completo ASC
  LIMIT 10;
END;
$$;

REVOKE ALL ON FUNCTION public.buscar_usuario_para_equipo(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.buscar_usuario_para_equipo(UUID, TEXT) TO authenticated;
