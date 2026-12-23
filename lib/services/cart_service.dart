import 'dart:typed_data';
import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:baul_pandora/app_state.dart';
import 'package:baul_pandora/auth/supabase_auth/auth_util.dart';
import 'package:baul_pandora/backend/schema/structs/carrito_struct.dart';
import 'package:baul_pandora/backend/schema/structs/index.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/services/image_optimizer_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

class SecureOrderResult {
  final bool success;
  final String? pedidoId;
  final double subtotal;
  final double descuento;
  final double total;
  final String status;
  final String? errorMessage;

  const SecureOrderResult({
    required this.success,
    this.pedidoId,
    this.subtotal = 0.0,
    this.descuento = 0.0,
    this.total = 0.0,
    this.status = 'pendiente',
    this.errorMessage,
  });
}

class CartService {
  static final CartService instance = CartService._internal();
  CartService._internal();

  String get _activeStoreId {
    final fromTheme = StoreThemeService.instance.currentStore?.id ?? '';
    if (fromTheme.isNotEmpty) return fromTheme;
    return FFAppState().activeStoreId;
  }

  /// Ejecuta el RPC transaccional `crear_pedido_seguro` en Supabase.
  /// Calcula precios autoritativos, valida stock, descuenta inventario una sola vez
  /// y registra pedido + pedido_items + inventory_logs + pago inicial pendiente.
  Future<SecureOrderResult> createOrderSecure({
    required String storeId,
    required List<Map<String, dynamic>> items,
    required Map<String, dynamic> shippingAddress,
    required Map<String, dynamic> datosPago,
    String? nombreCliente,
    String? emailCliente,
    String? telefonoCliente,
    bool esApartado = false,
    String? codigoCupon,
  }) async {
    if (storeId.trim().isEmpty) {
      return const SecureOrderResult(
        success: false,
        errorMessage: 'No hay una tienda activa seleccionada.',
      );
    }
    if (items.isEmpty) {
      return const SecureOrderResult(
        success: false,
        errorMessage: 'El pedido debe contener al menos un producto.',
      );
    }

    try {
      final normalizedItems = items
          .map((item) => {
                'product_id': (item['product_id'] ?? item['id']).toString(),
                'quantity': (item['quantity'] ?? item['cantidad'] as num?)?.toInt() ?? 1,
              })
          .where((item) =>
              (item['product_id'] as String).isNotEmpty &&
              (item['quantity'] as int) > 0)
          .toList();

      if (normalizedItems.isEmpty) {
        return const SecureOrderResult(
          success: false,
          errorMessage: 'No hay productos válidos para procesar.',
        );
      }

      final response = await SupaFlow.client.rpc(
        'crear_pedido_seguro',
        params: {
          'p_tienda_id': storeId,
          'p_items': normalizedItems,
          'p_shipping_address': shippingAddress,
          'p_datos_pago': datosPago,
          'p_nombre_cliente': nombreCliente,
          'p_email_cliente': emailCliente,
          'p_telefono_cliente': telefonoCliente,
          'p_es_apartado': esApartado,
          'p_codigo_cupon':
              (codigoCupon != null && codigoCupon.trim().isNotEmpty)
                  ? codigoCupon.trim()
                  : null,
        },
      );

      final data = response is Map
          ? Map<String, dynamic>.from(response)
          : <String, dynamic>{};

      final pedidoId = data['pedido_id']?.toString();
      if (pedidoId == null || pedidoId.isEmpty) {
        return const SecureOrderResult(
          success: false,
          errorMessage: 'El servidor no devolvió un ID de pedido válido.',
        );
      }

      return SecureOrderResult(
        success: true,
        pedidoId: pedidoId,
        subtotal: (data['subtotal'] as num?)?.toDouble() ?? 0.0,
        descuento: (data['descuento'] as num?)?.toDouble() ?? 0.0,
        total: (data['total'] as num?)?.toDouble() ?? 0.0,
        status: data['status']?.toString() ?? (esApartado ? 'apartado' : 'pendiente'),
      );
    } on PostgrestException catch (e) {
      debugPrint('Error Postgrest en crear_pedido_seguro: ${e.message}');
      return SecureOrderResult(
        success: false,
        errorMessage: e.message.isNotEmpty
            ? e.message
            : 'No se pudo registrar el pedido. Verifica el stock disponible.',
      );
    } catch (e) {
      debugPrint('Error en createOrderSecure: $e');
      return SecureOrderResult(
        success: false,
        errorMessage: 'No se pudo procesar el pedido: $e',
      );
    }
  }

  /// Agrega un producto al carrito.
  Future<void> addItem(String productId, double price,
      {int quantity = 1}) async {
    _updateLocalCart(productId, quantity);

    if (loggedIn && _activeStoreId.isNotEmpty) {
      try {
        final pedidoId = await _getOrCreateActiveCartId();
        final response = await SupaFlow.client
            .from('pedido_items')
            .select()
            .eq('pedido_id', pedidoId)
            .eq('product_id', productId)
            .maybeSingle();

        if (response != null) {
          await SupaFlow.client
              .from('pedido_items')
              .update({'quantity': (response['quantity'] ?? 0) + quantity}).eq(
                  'id', response['id']);
        } else {
          await SupaFlow.client.from('pedido_items').insert({
            'tienda_id': _activeStoreId,
            'pedido_id': pedidoId,
            'product_id': productId,
            'quantity': quantity,
            'price_at_purchase': price,
          });
        }
      } catch (e) {
        debugPrint('Error adding item: $e');
      }
    }
  }

  /// Actualiza la cantidad de un producto dentro de un apartado.
  Future<void> updateApartadoItem(String itemId, int newQuantity) async {
    try {
      if (newQuantity > 0) {
        await SupaFlow.client
            .from('pedido_items')
            .update({'quantity': newQuantity}).eq('id', itemId);
      } else {
        await SupaFlow.client.from('pedido_items').delete().eq('id', itemId);
      }
    } catch (e) {
      debugPrint('Error updating apartado item: $e');
    }
  }

  /// Resta una unidad de un producto.
  Future<void> decrementItem(String productId, double price) async {
    final appState = FFAppState();
    _updateLocalCart(productId, -1);

    if (loggedIn && appState.carritoActual.isNotEmpty) {
      try {
        final response = await SupaFlow.client
            .from('pedido_items')
            .select()
            .eq('pedido_id', appState.carritoActual)
            .eq('product_id', productId)
            .maybeSingle();

        if (response != null) {
          final int currentQty = (response['quantity'] as num?)?.toInt() ?? 0;
          if (currentQty > 1) {
            await SupaFlow.client
                .from('pedido_items')
                .update({'quantity': currentQty - 1}).eq('id', response['id']);
          } else {
            await SupaFlow.client
                .from('pedido_items')
                .delete()
                .eq('id', response['id']);
          }
        }
      } catch (e) {
        debugPrint('Error decrementing item: $e');
      }
    }
  }

  /// Elimina un producto completamente del carrito.
  Future<void> removeItem(String productId, double price) async {
    final appState = FFAppState();
    final List<CarritoStruct> currentItems = List.from(appState.itemsCarrito);
    final int index =
        currentItems.indexWhere((item) => item.idProducto == productId);

    if (index != -1) {
      currentItems.removeAt(index);
      appState.itemsCarrito = currentItems;
    }

    appState.itemsCarritoActual =
        appState.itemsCarritoActual.where((id) => id != productId).toList();

    if (loggedIn && appState.carritoActual.isNotEmpty) {
      try {
        await SupaFlow.client
            .from('pedido_items')
            .delete()
            .eq('pedido_id', appState.carritoActual)
            .eq('product_id', productId);
      } catch (e) {
        debugPrint('Error removing item: $e');
      }
    }
  }

  Future<double> getPendingBalance(String pedidoId) async {
    try {
      final response = await SupaFlow.client
          .from('pedidos')
          .select('saldo_pendiente')
          .eq('id', pedidoId)
          .maybeSingle();

      return (response?['saldo_pendiente'] as num?)?.toDouble() ?? 0.0;
    } catch (e) {
      debugPrint('Error fetching pending balance: $e');
      return 0.0;
    }
  }

  /// Obtiene el monto ya pagado (aprobado/confirmado) desde BD para pedidos de apartados seleccionados.
  Future<double> fetchVerifiedPaidTotalForPedidos(List<String> pedidoIds) async {
    if (pedidoIds.isEmpty) return 0.0;
    try {
      final rows = await SupaFlow.client
          .from('pedidos')
          .select('id, total_price, saldo_pendiente, paid_amount_usd')
          .inFilter('id', pedidoIds);
      double totalPaid = 0.0;
      for (final row in (rows as List)) {
        final paidUsd = (row['paid_amount_usd'] as num?)?.toDouble();
        if (paidUsd != null && paidUsd > 0) {
          totalPaid += paidUsd;
        } else {
          final total = (row['total_price'] as num?)?.toDouble() ?? 0.0;
          final pending = (row['saldo_pendiente'] as num?)?.toDouble() ?? total;
          final diff = total - pending;
          if (diff > 0) totalPaid += diff;
        }
      }
      return totalPaid;
    } catch (e) {
      debugPrint('Error fetching verified paid total: $e');
      return 0.0;
    }
  }

  /// Sincroniza el saldo pendiente de un pedido (solo para uso de staff/admin).
  Future<void> syncPendingBalance(String pedidoId) async {
    try {
      final items = await SupaFlow.client
          .from('pedido_items')
          .select('price_at_purchase, quantity')
          .eq('pedido_id', pedidoId);

      double totalPedido = 0.0;
      for (final item in (items as List)) {
        totalPedido += (item['price_at_purchase'] as num).toDouble() *
            (item['quantity'] as int);
      }

      final pagos = await SupaFlow.client
          .from('pagos')
          .select('monto')
          .eq('pedido_id', pedidoId)
          .inFilter('estado', ['aprobado', 'confirmado']);

      double totalPagado = 0.0;
      for (final pago in (pagos as List)) {
        totalPagado += (pago['monto'] as num).toDouble();
      }

      final double balance = (totalPedido - totalPagado).clamp(0.0, double.infinity);

      await SupaFlow.client.from('pedidos').update({
        'saldo_pendiente': balance,
        'paid_amount_usd': totalPagado,
        if (balance <= 0) 'status': 'pagado',
      }).eq('id', pedidoId);
    } catch (e) {
      debugPrint('Error syncing pending balance: $e');
    }
  }

  /// Obtiene los niveles de stock actuales para una lista de productos en la tienda activa.
  Future<List<Map<String, dynamic>>> checkStockLevels(
      List<dynamic> items) async {
    final storeId = _activeStoreId;
    final productIds =
        items.map((item) => item['id'].toString()).where((id) => id.isNotEmpty).toSet().toList();
    if (productIds.isEmpty || storeId.isEmpty) return [];

    final stockData = await SupaFlow.client
        .from('productos')
        .select('id, nombre, stock')
        .eq('tienda_id', storeId)
        .inFilter('id', productIds);

    return (stockData as List).map((item) {
      final int stock = (item['stock'] as num?)?.toInt() ?? 0;
      return {
        'id': item['id'],
        'nombre': item['nombre'],
        'stock': stock,
      };
    }).toList();
  }

  /// Valida el stock de los ítems en el carrito y ajusta las cantidades si es necesario.
  Future<List<String>> validateAndAdjustStock(List<dynamic> items) async {
    final storeId = _activeStoreId;
    final productIds =
        items.map((item) => item['id'].toString()).where((id) => id.isNotEmpty).toSet().toList();
    if (productIds.isEmpty || storeId.isEmpty) return [];

    final stockData = await SupaFlow.client
        .from('productos')
        .select('id, nombre, stock, stock_reservado')
        .eq('tienda_id', storeId)
        .inFilter('id', productIds);

    final stockMap = {for (var item in (stockData as List)) item['id']: item};
    final List<String> mensajesAjuste = [];

    for (final item in items) {
      final productStock = stockMap[item['id']];
      if (productStock == null) continue;

      final int stockDisponible = (productStock['stock'] as num?)?.toInt() ?? 0;
      final int cantidadCarrito = (item['cantidad'] as num?)?.toInt() ?? 1;

      final int cantidadAjustada = stockDisponible <= 0
          ? 0
          : (cantidadCarrito > stockDisponible
              ? stockDisponible
              : cantidadCarrito);

      if (cantidadCarrito != cantidadAjustada) {
        item['cantidad'] = cantidadAjustada;
        mensajesAjuste
            .add('${productStock['nombre']} (ajustado a $cantidadAjustada)');
      }
    }

    return mensajesAjuste;
  }

  /// Crea un apartado de forma 100% transaccional y segura mediante `crear_pedido_seguro`.
  Future<Map<String, dynamic>> apartarProductos({
    List<String>? productIdsSeleccionados,
    List<Map<String, dynamic>>? itemsToProcess,
    PagoStruct? datosPago,
    String? comprobanteUrl,
    bool esPagoInmediato = true,
  }) async {
    final appState = FFAppState();
    final storeId = _activeStoreId;

    final currentUser = SupaFlow.client.auth.currentUser;
    if (currentUser == null) {
      return {
        'success': false,
        'message': 'Debes iniciar sesión para apartar productos.',
      };
    }
    if (storeId.isEmpty) {
      return {
        'success': false,
        'message': 'No hay una tienda activa seleccionada.',
      };
    }

    List<CarritoStruct> itemsToProcessList = [];
    if (itemsToProcess != null) {
      itemsToProcessList = itemsToProcess
          .map((item) => CarritoStruct(
                idProducto: item['id'].toString(),
                cantidad: (item['cantidad'] as num).toInt(),
              ))
          .toList();
    } else {
      itemsToProcessList = productIdsSeleccionados != null
          ? appState.itemsCarrito
              .where(
                  (item) => productIdsSeleccionados.contains(item.idProducto))
              .toList()
          : appState.itemsCarrito;
    }

    if (itemsToProcessList.isEmpty) {
      return {'success': false, 'message': 'Carrito vacío'};
    }

    String emisorNombre = datosPago?.nombre ?? '';
    if (emisorNombre.isEmpty || emisorNombre == 'Anónimo') {
      emisorNombre =
          currentUser.userMetadata?['full_name']?.toString() ??
              currentUserDisplayName;
    }
    if (emisorNombre.isEmpty) emisorNombre = 'Cliente';

    final String emisorEmail = (datosPago?.email.isNotEmpty == true &&
            datosPago?.email != 'N/A')
        ? datosPago!.email
        : (currentUser.email ?? '');

    final isVes = datosPago != null && datosPago.montoVes > 0;
    final pagoPayload = <String, dynamic>{
      if (datosPago != null || comprobanteUrl != null) ...{
        'monto': datosPago?.montoUsd ?? 0.0,
        'moneda': isVes ? 'VES' : 'USD',
        'tipo': datosPago?.tipo ?? 'Apartado',
        'referencia': datosPago?.referencia ?? '',
        'comprobante_url': comprobanteUrl ?? '',
        'nombre_emisor': emisorNombre,
        'email_emisor': emisorEmail,
        'telefono_emisor': datosPago?.numeroTelefono ?? '',
        'banco_emisor': datosPago?.bancoEnviado ?? '',
        'amount_ves': datosPago?.montoVes ?? 0.0,
        'exchange_rate_applied': datosPago?.tasaAplicada ?? 0.0,
        'amount_usd_calculated': datosPago?.montoUsd ?? 0.0,
        'es_pago_inmediato': esPagoInmediato,
      }
    };

    final rpcResult = await createOrderSecure(
      storeId: storeId,
      items: itemsToProcessList
          .map((e) => {'product_id': e.idProducto, 'quantity': e.cantidad})
          .toList(),
      shippingAddress: const {'tipo_entrega': 'apartado'},
      datosPago: pagoPayload,
      nombreCliente: emisorNombre,
      emailCliente: emisorEmail,
      telefonoCliente: datosPago?.numeroTelefono,
      esApartado: true,
    );

    if (!rpcResult.success) {
      return {
        'success': false,
        'message': rpcResult.errorMessage ?? 'Error al procesar apartado',
      };
    }

    await _removeFromCart(
        itemsToProcessList.map((e) => e.idProducto).toList());

    return {
      'success': true,
      'message': 'Apartado creado con éxito',
      'pedidoId': rpcResult.pedidoId,
    };
  }

  /// Registra un abono/liquidación pendiente en `pagos` para un apartado existente.
  /// El stock ya fue reservado al crear el apartado y la confirmación final corresponde al vendedor.
  Future<Map<String, dynamic>> completeApartadoPayment({
    required String pedidoIdOriginal,
    required List<String> productIdsSeleccionados,
    required PagoStruct pago,
    String? comprobanteUrl,
  }) async {
    if (!loggedIn) {
      return {'success': false, 'message': 'Debes estar autenticado'};
    }

    try {
      final pedido = await SupaFlow.client
          .from('pedidos')
          .select('id, tienda_id')
          .eq('id', pedidoIdOriginal)
          .single();

      final tiendaId = pedido['tienda_id']?.toString() ?? _activeStoreId;
      if (tiendaId.isEmpty) {
        return {'success': false, 'message': 'No se pudo identificar la tienda del apartado.'};
      }

      final currentUserObj = SupaFlow.client.auth.currentUser;
      String emisorNombre = pago.nombre;
      if (emisorNombre.isEmpty || emisorNombre == 'Anónimo') {
        emisorNombre =
            currentUserObj?.userMetadata?['full_name']?.toString() ??
                currentUserDisplayName;
      }
      if (emisorNombre.isEmpty) emisorNombre = 'Cliente';

      final String emisorEmail =
          (pago.email.isNotEmpty && pago.email != 'N/A')
              ? pago.email
              : (currentUserObj?.email ?? '');

      final isVes = pago.montoVes > 0;
      final pagoRow = await SupaFlow.client
          .from('pagos')
          .insert({
            'tienda_id': tiendaId,
            'pedido_id': pedidoIdOriginal,
            'monto': pago.montoUsd,
            'moneda': isVes ? 'VES' : 'USD',
            'tipo': pago.tipo.isNotEmpty ? pago.tipo : 'Abono Apartado',
            'amount_ves': pago.montoVes,
            'exchange_rate_applied': pago.tasaAplicada,
            'amount_usd_calculated': pago.montoUsd,
            'comprobante_url': comprobanteUrl,
            'referencia': pago.referencia,
            'banco_emisor': pago.bancoEnviado,
            'nombre_emisor': emisorNombre,
            'email_emisor': emisorEmail,
            'telefono_emisor': pago.numeroTelefono,
            'estado': 'pendiente',
          })
          .select('id')
          .single();

      try {
        await SupaFlow.client.from('pago_pedidos').insert({
          'pago_id': pagoRow['id'],
          'pedido_id': pedidoIdOriginal,
        });
      } catch (_) {}

      return {
        'success': true,
        'message': 'Abono enviado correctamente. Quedará aplicado al ser verificado por la tienda.',
      };
    } catch (e) {
      debugPrint('Error completeApartadoPayment: $e');
      return {'success': false, 'message': 'Error al registrar el abono: $e'};
    }
  }

  Future<List<Map<String, dynamic>>> fetchApartados() async {
    if (!loggedIn) return [];
    final storeId = _activeStoreId;
    if (storeId.isEmpty) return [];

    try {
      final user = SupaFlow.client.auth.currentUser!;
      final pedidos = await SupaFlow.client
          .from('pedidos')
          .select(
              'id, total_price, saldo_pendiente, pedido_items(id, product_id, quantity, price_at_purchase, productos(nombre, stock))')
          .eq('cliente_id', user.id)
          .eq('tienda_id', storeId)
          .eq('status', 'apartado');

      return (pedidos as List<dynamic>).map((pedido) {
        final items = (pedido['pedido_items'] as List<dynamic>? ?? []);
        double totalPedido = 0.0;
        for (final item in items) {
          totalPedido += ((item['price_at_purchase'] as num?)?.toDouble() ?? 0.0) *
              ((item['quantity'] as num?)?.toInt() ?? 1);
        }
        final double saldoPendiente =
            (pedido['saldo_pendiente'] as num?)?.toDouble() ?? totalPedido;
        final double totalPagado = (totalPedido - saldoPendiente).clamp(0.0, double.infinity);

        return {
          'pedido_id': pedido['id'],
          'saldo_pendiente': saldoPendiente,
          'monto_pagado': totalPagado,
          'items': items.map((item) {
            final producto = item['productos'] ?? {};
            return {
              'id': item['id'],
              'product_id': item['product_id'],
              'nombre': producto['nombre'] ?? 'Producto',
              'cantidad': item['quantity'],
              'cantidad_original': item['quantity'],
              'precio': item['price_at_purchase'],
              'stock': producto['stock'] ?? 0,
            };
          }).toList(),
        };
      }).toList();
    } catch (e) {
      debugPrint('Error fetching apartados: $e');
      return [];
    }
  }

  /// Sube el comprobante optimizado al bucket `comprobantes` (compatible con Web y Móvil sin dart:io).
  Future<String?> uploadPaymentProof(
      dynamic fileOrBytes, String pedidoId) async {
    try {
      Uint8List? rawBytes;
      if (fileOrBytes is Uint8List) {
        rawBytes = fileOrBytes;
      } else if (fileOrBytes is XFile) {
        rawBytes = await fileOrBytes.readAsBytes();
      }
      if (rawBytes == null) return null;

      final optimized = await ImageOptimizerService.optimizeImage(
        rawBytes,
        fileName: 'proof.jpg',
      );
      final fileName =
          'pagos/${pedidoId}_${DateTime.now().millisecondsSinceEpoch}.${optimized.extension}';
      await SupaFlow.client.storage.from('comprobantes').uploadBinary(
            fileName,
            optimized.bytes,
            fileOptions: FileOptions(
              contentType: optimized.contentType,
              cacheControl: '31536000',
              upsert: true,
            ),
          );
      return SupaFlow.client.storage
          .from('comprobantes')
          .getPublicUrl(fileName);
    } catch (e) {
      debugPrint('Error uploadPaymentProof: $e');
      return null;
    }
  }

  Future<String?> uploadPaymentProofBytes(
      Uint8List bytes, String pedidoId) async {
    return uploadPaymentProof(bytes, pedidoId);
  }

  Future<void> deletePaymentProof(String url) async {
    try {
      final fileName = url.split('/').last.split('?').first;
      if (fileName.isEmpty) return;
      await SupaFlow.client.storage
          .from('comprobantes')
          .remove(['pagos/$fileName']);
    } catch (e) {
      debugPrint('Error al eliminar comprobante: $e');
    }
  }

  Future<void> clearCart() async {
    final appState = FFAppState();
    appState.itemsCarrito = [];
    appState.itemsCarritoActual = [];
    if (loggedIn && appState.carritoActual.isNotEmpty) {
      try {
        await SupaFlow.client
            .from('pedido_items')
            .delete()
            .eq('pedido_id', appState.carritoActual);
        await SupaFlow.client
            .from('pedidos')
            .delete()
            .eq('id', appState.carritoActual)
            .eq('status', 'carrito');
      } catch (e) {
        debugPrint('Error clearing remote cart: $e');
      }
    }
    appState.carritoActual = '';
  }

  Future<void> removePurchasedItems(List<String> productIds) async {
    final appState = FFAppState();

    appState.itemsCarrito = appState.itemsCarrito
        .where((item) => !productIds.contains(item.idProducto))
        .toList();

    appState.itemsCarritoActual = appState.itemsCarritoActual
        .where((id) => !productIds.contains(id))
        .toList();

    if (loggedIn && appState.carritoActual.isNotEmpty) {
      try {
        if (productIds.isNotEmpty) {
          await SupaFlow.client
              .from('pedido_items')
              .delete()
              .eq('pedido_id', appState.carritoActual)
              .inFilter('product_id', productIds);
        }

        final remainingItems = await SupaFlow.client
            .from('pedido_items')
            .select('id')
            .eq('pedido_id', appState.carritoActual);

        if ((remainingItems as List).isEmpty) {
          await SupaFlow.client
              .from('pedidos')
              .delete()
              .eq('id', appState.carritoActual)
              .eq('status', 'carrito');
          appState.carritoActual = '';
        }
      } catch (e) {
        debugPrint('Error removing purchased items from remote cart: $e');
      }
    } else if (appState.itemsCarrito.isEmpty) {
      appState.carritoActual = '';
    }
  }

  Future<void> fetchRemoteCart() async {
    final appState = FFAppState();
    final user = SupaFlow.client.auth.currentUser;
    final storeId = _activeStoreId;
    if (user == null || storeId.isEmpty) return;

    try {
      final response = await SupaFlow.client
          .from('pedidos')
          .select('id')
          .eq('cliente_id', user.id)
          .eq('tienda_id', storeId)
          .eq('status', 'carrito')
          .maybeSingle();

      if (response == null) {
        appState.carritoActual = '';
        appState.itemsCarrito = [];
        return;
      }

      final String pedidoId = response['id'];
      appState.carritoActual = pedidoId;

      final items = await SupaFlow.client
          .from('pedido_items')
          .select()
          .eq('pedido_id', pedidoId);

      if ((items as List).isEmpty) {
        appState.itemsCarrito = [];
        return;
      }

      final List<CarritoStruct> remoteItems = items.map((row) {
        return CarritoStruct(
          idProducto: row['product_id'] as String,
          cantidad: (row['quantity'] as num?)?.toInt() ?? 1,
        );
      }).toList();

      appState.itemsCarrito = remoteItems;
    } catch (e) {
      debugPrint('Error fetching remote cart: $e');
    }
  }

  Future<void> syncGuestCartToRemote() async {
    final appState = FFAppState();
    final storeId = _activeStoreId;
    if (storeId.isEmpty) return;

    final localItems = List<CarritoStruct>.from(appState.itemsCarrito);
    if (localItems.isEmpty) {
      await fetchRemoteCart();
      return;
    }

    try {
      final user = SupaFlow.client.auth.currentUser;
      if (user == null) return;

      final existingCart = await SupaFlow.client
          .from('pedidos')
          .select('id')
          .eq('cliente_id', user.id)
          .eq('tienda_id', storeId)
          .eq('status', 'carrito')
          .maybeSingle();

      String pedidoId;
      if (existingCart != null) {
        pedidoId = existingCart['id'];
      } else {
        final newPedido = await SupaFlow.client
            .from('pedidos')
            .insert({
              'cliente_id': user.id,
              'tienda_id': storeId,
              'status': 'carrito',
              'created_at': DateTime.now().toIso8601String(),
            })
            .select()
            .single();
        pedidoId = newPedido['id'];
      }

      appState.carritoActual = pedidoId;

      final itemsToInsert = localItems
          .map((item) => {
                'tienda_id': storeId,
                'pedido_id': pedidoId,
                'product_id': item.idProducto,
                'quantity': item.cantidad,
              })
          .toList();

      await SupaFlow.client.from('pedido_items').insert(itemsToInsert);
      await fetchRemoteCart();
    } catch (e) {
      debugPrint('Error syncing guest cart: $e');
    }
  }

  Future<void> _removeFromCart(List<String> productIds) async {
    final appState = FFAppState();

    appState.itemsCarrito = appState.itemsCarrito
        .where((i) => !productIds.contains(i.idProducto))
        .toList();
    appState.itemsCarritoActual = appState.itemsCarritoActual
        .where((id) => !productIds.contains(id))
        .toList();

    if (appState.carritoActual.isNotEmpty) {
      try {
        await SupaFlow.client
            .from('pedido_items')
            .delete()
            .eq('pedido_id', appState.carritoActual)
            .inFilter('product_id', productIds);
      } catch (e) {
        debugPrint('Error removing items from remote cart: $e');
      }
    }
  }

  void _updateLocalCart(String productId, int quantityChange) {
    final appState = FFAppState();
    final List<CarritoStruct> currentItems = List.from(appState.itemsCarrito);
    final int index =
        currentItems.indexWhere((item) => item.idProducto == productId);
    if (index != -1) {
      currentItems[index].cantidad += quantityChange;
      if (currentItems[index].cantidad <= 0) currentItems.removeAt(index);
    } else if (quantityChange > 0) {
      currentItems
          .add(CarritoStruct(idProducto: productId, cantidad: quantityChange));
    }
    appState.itemsCarrito = currentItems;
  }

  Future<String> _getOrCreateActiveCartId() async {
    final appState = FFAppState();
    final storeId = _activeStoreId;
    if (storeId.isEmpty) {
      throw Exception('No hay una tienda activa seleccionada.');
    }
    if (appState.carritoActual.isNotEmpty) return appState.carritoActual;
    final user = SupaFlow.client.auth.currentUser!;

    final existingCart = await SupaFlow.client
        .from('pedidos')
        .select('id')
        .eq('cliente_id', user.id)
        .eq('tienda_id', storeId)
        .eq('status', 'carrito')
        .maybeSingle();

    if (existingCart != null) {
      final String id = existingCart['id'];
      appState.carritoActual = id;
      return id;
    }

    final newPedido = await SupaFlow.client
        .from('pedidos')
        .insert({
          'cliente_id': user.id,
          'tienda_id': storeId,
          'status': 'carrito',
        })
        .select()
        .single();
    appState.carritoActual = newPedido['id'];
    return newPedido['id'];
  }
}
