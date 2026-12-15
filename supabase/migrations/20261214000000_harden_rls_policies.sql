-- ============================================================================
-- Endurecimiento de Políticas RLS para Bottekia (Multi-tenant SaaS)
-- Ejecutar en Supabase SQL Editor (proyecto oxklenzljlffrlyoavag)
-- ============================================================================

-- 1. Eliminar políticas PERMISSIVE abiertas que anulaban la seguridad
DROP POLICY IF EXISTS "AllCategorias" ON public.categorias;
DROP POLICY IF EXISTS "AllPedidos" ON public.pedidos;
DROP POLICY IF EXISTS "AllProductos" ON public.productos;
DROP POLICY IF EXISTS "AllIntegraciones" ON public.tienda_integraciones;
DROP POLICY IF EXISTS "AllTiendas" ON public.tiendas;
DROP POLICY IF EXISTS "AllUsuarios" ON public.usuarios;

-- 2. Asegurar que RLS esté habilitado en todas las tablas
ALTER TABLE public.categorias ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inventory_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pedidos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.productos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reglas_descuento ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tienda_integraciones ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tiendas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.usuarios ENABLE ROW LEVEL SECURITY;

-- 3. Políticas seguras para tienda_integraciones (solo dueño de tienda o super_admin)
DROP POLICY IF EXISTS "Gestion integraciones solo dueno de tienda" ON public.tienda_integraciones;
CREATE POLICY "Gestion integraciones solo dueno de tienda"
ON public.tienda_integraciones
FOR ALL
TO authenticated
USING (
  tienda_id IN (SELECT id FROM public.tiendas WHERE dueno_id = auth.uid())
  OR EXISTS (SELECT 1 FROM public.usuarios WHERE id = auth.uid() AND rol = 'super_admin')
)
WITH CHECK (
  tienda_id IN (SELECT id FROM public.tiendas WHERE dueno_id = auth.uid())
  OR EXISTS (SELECT 1 FROM public.usuarios WHERE id = auth.uid() AND rol = 'super_admin')
);

-- 4. Políticas seguras para tiendas (permitir a usuarios autenticados crear su propia tienda)
DROP POLICY IF EXISTS "Usuario autenticado puede crear su tienda" ON public.tiendas;
CREATE POLICY "Usuario autenticado puede crear su tienda"
ON public.tiendas
FOR INSERT
TO authenticated
WITH CHECK (dueno_id = auth.uid());

-- 5. Políticas seguras para usuarios (cada usuario ve/edita solo su perfil, sin auto-escalar a super_admin)
DROP POLICY IF EXISTS "Usuario lee su propio perfil" ON public.usuarios;
CREATE POLICY "Usuario lee su propio perfil"
ON public.usuarios
FOR SELECT
TO authenticated
USING (
  id = auth.uid()
  OR EXISTS (SELECT 1 FROM public.usuarios u WHERE u.id = auth.uid() AND u.rol = 'super_admin')
);

DROP POLICY IF EXISTS "Usuario crea su propio perfil" ON public.usuarios;
CREATE POLICY "Usuario crea su propio perfil"
ON public.usuarios
FOR INSERT
TO authenticated
WITH CHECK (
  id = auth.uid()
  AND rol IN ('cliente', 'dueno_tienda')
);

DROP POLICY IF EXISTS "Usuario actualiza su propio perfil" ON public.usuarios;
CREATE POLICY "Usuario actualiza su propio perfil"
ON public.usuarios
FOR UPDATE
TO authenticated
USING (id = auth.uid())
WITH CHECK (
  id = auth.uid()
  AND rol IN ('cliente', 'dueno_tienda')
);
