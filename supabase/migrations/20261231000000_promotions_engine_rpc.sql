-- =============================================================================
-- Bottekia — Upgrade opcional del RPC crear_pedido_seguro para validar en servidor
-- promociones automáticas (temporada, categoría, producto, 2x1, 3x2, VIP/puntos)
-- además de cupones promocionales desde `public.reglas_descuento`.
-- =============================================================================

-- Política RLS actualizada en reglas_descuento para que staff con permiso
-- `gestionar_productos` o `configurar_tienda` también puedan administrar promociones.
DROP POLICY IF EXISTS "reglas_descuento_manage_store_staff" ON public.reglas_descuento;
CREATE POLICY "reglas_descuento_manage_store_staff" ON public.reglas_descuento
  FOR ALL TO authenticated
  USING (
    (SELECT private.has_store_permission(tienda_id::uuid, 'gestionar_productos'))
    OR (SELECT private.has_store_permission(tienda_id::uuid, 'configurar_tienda'))
  )
  WITH CHECK (
    (SELECT private.has_store_permission(tienda_id::uuid, 'gestionar_productos'))
    OR (SELECT private.has_store_permission(tienda_id::uuid, 'configurar_tienda'))
  );

-- Permite que todos los administradores de tienda (con permiso) gestionen promociones
-- sin depender de migraciones extra en columnas porque `reglas_descuento` ya tiene:
-- nombre, codigo_cupon, tipo_alcance, tipo_valor, valor, aplica_a_ids,
-- monto_minimo, puntos_requeridos, limite_usos, usos_actuales, activo, fecha_inicio, fecha_fin.
CREATE OR REPLACE FUNCTION public.crear_pedido_seguro(
  p_tienda_id UUID,
  p_items JSONB,
  p_nombre_cliente TEXT DEFAULT NULL,
  p_email_cliente TEXT DEFAULT NULL,
  p_telefono_cliente TEXT DEFAULT NULL,
  p_shipping_address JSONB DEFAULT NULL,
  p_datos_pago JSONB DEFAULT NULL,
  p_es_apartado BOOLEAN DEFAULT false,
  p_codigo_cupon TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, private
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_store RECORD;
  v_item JSONB;
  v_prod RECORD;
  v_qty INTEGER;
  v_subtotal NUMERIC(12,2) := 0;
  v_auto_descuento NUMERIC(12,2) := 0;
  v_cupon_descuento NUMERIC(12,2) := 0;
  v_descuento NUMERIC(12,2) := 0;
  v_total NUMERIC(12,2) := 0;
  v_cupon RECORD;
  v_rule RECORD;
  v_line_subtotal NUMERIC(12,2);
  v_best_line_discount NUMERIC(12,2);
  v_rule_discount NUMERIC(12,2);
  v_user_points INTEGER := 0;
  v_plazo_dias INTEGER := 7;
  v_pedido_id UUID;
  v_status TEXT;
  v_has_stock_trigger BOOLEAN := false;
BEGIN
  IF p_tienda_id IS NULL THEN
    RAISE EXCEPTION 'tienda_id es obligatorio';
  END IF;

  SELECT * INTO v_store FROM public.tiendas WHERE id = p_tienda_id AND activa = true;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'La tienda seleccionada no existe o está inactiva';
  END IF;

  IF v_uid IS NULL AND COALESCE(v_store.permite_invitados, true) = false THEN
    RAISE EXCEPTION 'Esta tienda requiere iniciar sesión para comprar';
  END IF;

  IF p_es_apartado AND COALESCE(v_store.permite_apartados, false) = false THEN
    RAISE EXCEPTION 'Esta tienda no tiene habilitada la opción de apartados';
  END IF;

  IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'El carrito no puede estar vacío';
  END IF;

  IF v_uid IS NOT NULL THEN
    SELECT COALESCE(loyalty_points, 0) INTO v_user_points
    FROM public.usuarios WHERE id = v_uid;
  END IF;

  -- Plazo configurable de apartado desde config_apariencia (por defecto 7 días)
  BEGIN
    v_plazo_dias := GREATEST(1, LEAST(90, COALESCE((v_store.config_apariencia ->> 'apartado_plazo_dias')::INTEGER, 7)));
  EXCEPTION WHEN OTHERS THEN
    v_plazo_dias := 7;
  END;

  SELECT EXISTS (
    SELECT 1
    FROM pg_trigger t
    JOIN pg_proc p ON p.oid = t.tgfoid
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

    SELECT id, nombre, precio, stock, categorias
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

  -- 2a) Evaluar promociones automáticas (tienda, categoría, producto, VIP/puntos, 2x1, 3x2)
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items)
  LOOP
    v_qty := COALESCE((v_item ->> 'quantity')::INTEGER, 0);
    SELECT id, precio, categorias INTO v_prod
    FROM public.productos
    WHERE id = (v_item ->> 'product_id')::UUID AND tienda_id = p_tienda_id;

    v_line_subtotal := v_prod.precio * v_qty;
    v_best_line_discount := 0;

    FOR v_rule IN
      SELECT *
      FROM public.reglas_descuento
      WHERE tienda_id::text = p_tienda_id::text
        AND activo = true
        AND tipo_alcance <> 'cupon'
        AND (fecha_inicio IS NULL OR fecha_inicio <= now())
        AND (fecha_fin IS NULL OR fecha_fin >= now())
        AND (COALESCE(limite_usos, 0) = 0 OR COALESCE(usos_actuales, 0) < limite_usos)
        AND v_subtotal >= COALESCE(monto_minimo, 0)
    LOOP
      IF (
        v_rule.tipo_alcance = 'tienda'
        OR (v_rule.tipo_alcance = 'producto' AND v_prod.id::text = ANY(COALESCE(v_rule.aplica_a_ids, '{}')))
        OR (v_rule.tipo_alcance = 'categoria' AND COALESCE(v_prod.categorias, '{}') && COALESCE(v_rule.aplica_a_ids, '{}'))
        OR (
          v_rule.tipo_alcance = 'usuario' AND (
            (v_uid IS NOT NULL AND v_uid::text = ANY(COALESCE(v_rule.aplica_a_ids, '{}')))
            OR (COALESCE(v_rule.puntos_requeridos, 0) > 0 AND v_user_points >= v_rule.puntos_requeridos)
          )
        )
      ) THEN
        v_rule_discount := 0;
        IF v_rule.tipo_valor = 'porcentaje' THEN
          v_rule_discount := ROUND(v_line_subtotal * (LEAST(100, GREATEST(0, v_rule.valor)) / 100.0), 2);
        ELSIF v_rule.tipo_valor = 'monto_fijo' THEN
          v_rule_discount := LEAST(v_line_subtotal, GREATEST(0, v_rule.valor) * v_qty);
        ELSIF v_rule.tipo_valor = '2x1' THEN
          v_rule_discount := FLOOR(v_qty / 2.0) * v_prod.precio;
        ELSIF v_rule.tipo_valor = '3x2' THEN
          v_rule_discount := FLOOR(v_qty / 3.0) * v_prod.precio;
        END IF;

        IF v_rule_discount > v_best_line_discount THEN
          v_best_line_discount := v_rule_discount;
        END IF;
      END IF;
    END LOOP;

    v_auto_descuento := v_auto_descuento + v_best_line_discount;
  END LOOP;

  -- 2b) Aplicar cupón promocional válido si se envió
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
      AND (COALESCE(puntos_requeridos, 0) = 0 OR v_user_points >= puntos_requeridos)
    FOR UPDATE;

    IF FOUND THEN
      IF v_cupon.tipo_valor = 'porcentaje' THEN
        v_cupon_descuento := ROUND(GREATEST(0, v_subtotal - v_auto_descuento) * (LEAST(100, GREATEST(0, v_cupon.valor)) / 100.0), 2);
      ELSIF v_cupon.tipo_valor = 'monto_fijo' THEN
        v_cupon_descuento := LEAST(GREATEST(0, v_subtotal - v_auto_descuento), GREATEST(0, v_cupon.valor));
      END IF;
      UPDATE public.reglas_descuento SET usos_actuales = COALESCE(usos_actuales, 0) + 1 WHERE id = v_cupon.id;
    END IF;
  END IF;

  v_descuento := LEAST(v_subtotal, v_auto_descuento + v_cupon_descuento);
  v_total := GREATEST(0, v_subtotal - v_descuento);
  v_status := CASE WHEN p_es_apartado THEN 'apartado' ELSE 'pendiente' END;

  -- 3) Insertar pedido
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
    CASE WHEN p_es_apartado THEN now() + make_interval(days => v_plazo_dias) ELSE NULL END
  )
  RETURNING id INTO v_pedido_id;

  -- 4) Insertar ítems y descontar stock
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
      'venta',
      'Pedido #' || substr(v_pedido_id::text, 1, 8)
    );

    IF NOT v_has_stock_trigger THEN
      UPDATE public.productos
      SET stock = GREATEST(0, stock - v_qty)
      WHERE id = v_prod.id AND tienda_id = p_tienda_id;
    END IF;
  END LOOP;

  RETURN jsonb_build_object(
    'pedido_id', v_pedido_id,
    'subtotal', v_subtotal,
    'descuento', v_descuento,
    'total', v_total,
    'status', v_status
  );
END;
$$;
