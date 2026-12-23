import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:baul_pandora/auth/supabase_auth/auth_util.dart';
import 'package:baul_pandora/services/cart_service.dart';

class WhatsAppOrderCustomerInfo {
  final String name;
  final String phone;
  final String deliveryType; // 'domicilio' o 'retiro'
  final String? address;
  final String paymentMethod;
  final String? paymentReference;
  final String? notes;

  WhatsAppOrderCustomerInfo({
    required this.name,
    required this.phone,
    this.deliveryType = 'domicilio',
    this.address,
    required this.paymentMethod,
    this.paymentReference,
    this.notes,
  });
}

class WhatsAppOrderItem {
  final String id;
  final String nombre;
  final int cantidad;
  final double precioUnitario;
  final double subtotal;

  WhatsAppOrderItem({
    required this.id,
    required this.nombre,
    required this.cantidad,
    required this.precioUnitario,
    required this.subtotal,
  });

  factory WhatsAppOrderItem.fromMap(Map<String, dynamic> map) {
    final qty = (map['cantidad'] as num?)?.toInt() ?? 1;
    final price = (map['precio'] as num?)?.toDouble() ?? 0.0;
    final sub = (map['subtotal'] as num?)?.toDouble() ?? (qty * price);

    return WhatsAppOrderItem(
      id: (map['idProducto'] ?? map['id'])?.toString() ?? '',
      nombre: map['nombre']?.toString() ?? 'Producto',
      cantidad: qty,
      precioUnitario: price,
      subtotal: sub,
    );
  }
}

class WhatsAppOrderResult {
  final bool success;
  final bool launchedWhatsApp;
  final String? pedidoId;
  final double? serverTotal;
  final String? errorMessage;

  const WhatsAppOrderResult({
    required this.success,
    this.launchedWhatsApp = false,
    this.pedidoId,
    this.serverTotal,
    this.errorMessage,
  });
}

class WhatsAppOrderService {
  static final WhatsAppOrderService instance = WhatsAppOrderService._internal();
  WhatsAppOrderService._internal();

  /// Limpia y formatea el número de WhatsApp para enlace universal wa.me
  String cleanPhoneNumber(String rawPhone) {
    String cleaned = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');

    // Formato Venezuela (0412, 0414, 0424, 0416, 0426) -> 58412...
    if (cleaned.startsWith('0') && cleaned.length == 11) {
      cleaned = '58${cleaned.substring(1)}';
    } else if (cleaned.length == 10 &&
        (cleaned.startsWith('412') ||
            cleaned.startsWith('414') ||
            cleaned.startsWith('424') ||
            cleaned.startsWith('416') ||
            cleaned.startsWith('426'))) {
      cleaned = '58$cleaned';
    }

    return cleaned;
  }

  /// Verifica si un número de teléfono es válido para abrir WhatsApp (sin placeholders).
  bool hasValidWhatsAppPhone(String? rawPhone) {
    if (rawPhone == null || rawPhone.trim().isEmpty) return false;
    final cleaned = cleanPhoneNumber(rawPhone);
    return cleaned.length >= 10 && cleaned != '584120000000';
  }

  /// Construye el mensaje de texto estructurado y formateado para WhatsApp
  String formatOrderMessage({
    required String storeName,
    required String orderNumber,
    required List<WhatsAppOrderItem> items,
    required double totalUsd,
    double? bcvRate,
    required WhatsAppOrderCustomerInfo customer,
  }) {
    final buffer = StringBuffer();

    buffer.writeln('🛍️ *NUEVO PEDIDO - $storeName*');
    buffer.writeln('📋 *Pedido:* #$orderNumber');
    buffer.writeln(
        '📅 *Fecha:* ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}');
    buffer.writeln('----------------------------------');
    buffer.writeln('📦 *PRODUCTOS:*');

    for (final item in items) {
      buffer.writeln(
          '• ${item.cantidad}x ${item.nombre} (\$${item.precioUnitario.toStringAsFixed(2)} c/u) = *\$${item.subtotal.toStringAsFixed(2)}*');
    }

    buffer.writeln('----------------------------------');
    buffer.writeln('💰 *TOTAL:* \$${totalUsd.toStringAsFixed(2)} USD');

    if (bcvRate != null && bcvRate > 0) {
      final totalBs = totalUsd * bcvRate;
      buffer.writeln(
          '🇻🇪 *Equivalente en Bs:* Bs. ${totalBs.toStringAsFixed(2)} (Tasa: ${bcvRate.toStringAsFixed(2)})');
    }

    buffer.writeln('----------------------------------');
    buffer.writeln('📍 *DATOS DE ENTREGA & CLIENTE:*');
    buffer.writeln('👤 *Nombre:* ${customer.name}');
    buffer.writeln('📞 *Teléfono:* ${customer.phone}');
    buffer.writeln(
        '🚚 *Tipo:* ${customer.deliveryType == 'retiro' ? 'Retiro en Tienda' : 'Envío a Domicilio'}');

    if (customer.deliveryType != 'retiro' &&
        customer.address != null &&
        customer.address!.isNotEmpty) {
      buffer.writeln('🏠 *Dirección:* ${customer.address}');
    }

    buffer.writeln('💳 *Método de Pago:* ${customer.paymentMethod}');

    if (customer.paymentReference != null &&
        customer.paymentReference!.isNotEmpty) {
      buffer.writeln('🔢 *Referencia:* ${customer.paymentReference}');
    }

    if (customer.notes != null && customer.notes!.isNotEmpty) {
      buffer.writeln('📝 *Notas:* ${customer.notes}');
    }

    buffer.writeln('----------------------------------');
    buffer.writeln(
        '✅ *¡Por favor confirma la disponibilidad y datos de pago para procesar mi orden!*');

    return buffer.toString();
  }

  /// Crea el pedido de forma segura en Supabase (`crear_pedido_seguro`) y abre WhatsApp.
  /// Falla de forma explícita si el teléfono es inválido o si el servidor rechaza el pedido (ej. sin stock).
  Future<WhatsAppOrderResult> submitAndOpenWhatsApp({
    required String storeId,
    required String storeName,
    required String? storePhone,
    required List<WhatsAppOrderItem> items,
    required double totalUsd,
    double? bcvRate,
    required WhatsAppOrderCustomerInfo customer,
  }) async {
    if (storeId.trim().isEmpty) {
      return const WhatsAppOrderResult(
        success: false,
        errorMessage: 'No hay una tienda activa para registrar el pedido.',
      );
    }

    if (!hasValidWhatsAppPhone(storePhone)) {
      return const WhatsAppOrderResult(
        success: false,
        errorMessage: 'Esta tienda no tiene un número de WhatsApp válido configurado.',
      );
    }

    final paymentDetails = <String, dynamic>{
      'tipo': customer.paymentMethod,
      'metodo': customer.paymentMethod,
      'referencia': customer.paymentReference ?? '',
      'canal': 'whatsapp',
      'cliente_nombre': customer.name,
      'cliente_telefono': customer.phone,
      'notas': customer.notes ?? '',
    };

    final shippingAddress = <String, dynamic>{
      'nombre_receptor': customer.name,
      'telefono': customer.phone,
      'tipo_entrega': customer.deliveryType,
      'direccion': customer.deliveryType == 'retiro'
          ? 'Retiro en Tienda'
          : (customer.address ?? ''),
    };

    // 1. Registrar el pedido de forma atómica en el servidor (calcula precios y descuenta stock)
    final rpcResult = await CartService.instance.createOrderSecure(
      storeId: storeId,
      items: items
          .map((item) => {'product_id': item.id, 'quantity': item.cantidad})
          .toList(),
      shippingAddress: shippingAddress,
      datosPago: paymentDetails,
      nombreCliente: customer.name,
      emailCliente: currentUserEmail.isNotEmpty ? currentUserEmail : null,
      telefonoCliente: customer.phone,
      esApartado: false,
    );

    if (!rpcResult.success || rpcResult.pedidoId == null) {
      return WhatsAppOrderResult(
        success: false,
        errorMessage: rpcResult.errorMessage ??
            'No se pudo registrar el pedido en la tienda. Intenta nuevamente.',
      );
    }

    final shortCode = rpcResult.pedidoId!.length >= 8
        ? rpcResult.pedidoId!.substring(0, 8).toUpperCase()
        : rpcResult.pedidoId!.toUpperCase();
    final verifiedTotal = rpcResult.total > 0 ? rpcResult.total : totalUsd;

    // 2. Formatear y abrir WhatsApp con el total y código confirmado por el servidor
    final message = formatOrderMessage(
      storeName: storeName,
      orderNumber: shortCode,
      items: items,
      totalUsd: verifiedTotal,
      bcvRate: bcvRate,
      customer: customer,
    );

    final targetPhone = cleanPhoneNumber(storePhone!);
    final url = 'https://wa.me/$targetPhone?text=${Uri.encodeComponent(message)}';

    bool launched = false;
    try {
      final uri = Uri.parse(url);
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Error abriendo enlace de WhatsApp: $e');
    }

    return WhatsAppOrderResult(
      success: true,
      launchedWhatsApp: launched,
      pedidoId: rpcResult.pedidoId,
      serverTotal: verifiedTotal,
    );
  }
}
