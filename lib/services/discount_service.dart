import 'package:flutter/foundation.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';

/// Alcances oficiales de promociones y descuentos (`public.reglas_descuento.tipo_alcance`).
const Map<String, String> kDiscountScopeLabels = {
  'tienda': 'Toda la tienda',
  'categoria': 'Categorías específicas',
  'producto': 'Productos específicos',
  'cupon': 'Cupón promocional',
  'usuario': 'Clientes VIP / Puntos',
};

/// Tipos de beneficio (`public.reglas_descuento.tipo_valor`).
const Map<String, String> kDiscountValueTypeLabels = {
  'porcentaje': 'Porcentaje (%)',
  'monto_fijo': 'Monto fijo (\$ USD)',
  '2x1': '2x1 (Lleva 2, paga 1)',
  '3x2': '3x2 (Lleva 3, paga 2)',
};

/// Regla de promoción o descuento almacenada en `public.reglas_descuento`.
class DiscountRule {
  final String id;
  final String tiendaId;
  final String nombre;
  final String? codigoCupon;
  final String tipoAlcance; // tienda, categoria, producto, cupon, usuario
  final String tipoValor; // porcentaje, monto_fijo, 2x1, 3x2
  final double valor;
  final List<String> aplicaAIds;
  final double montoMinimo;
  final int puntosRequeridos;
  final int limiteUsos;
  final int usosActuales;
  final bool activo;
  final DateTime? fechaInicio;
  final DateTime? fechaFin;
  final DateTime? createdAt;

  const DiscountRule({
    this.id = '',
    required this.tiendaId,
    required this.nombre,
    this.codigoCupon,
    this.tipoAlcance = 'tienda',
    this.tipoValor = 'porcentaje',
    this.valor = 0.0,
    this.aplicaAIds = const [],
    this.montoMinimo = 0.0,
    this.puntosRequeridos = 0,
    this.limiteUsos = 0,
    this.usosActuales = 0,
    this.activo = true,
    this.fechaInicio,
    this.fechaFin,
    this.createdAt,
  });

  bool get isCoupon =>
      tipoAlcance == 'cupon' || (codigoCupon != null && codigoCupon!.trim().isNotEmpty);

  bool get isBundlePromo => tipoValor == '2x1' || tipoValor == '3x2';

  bool isCurrentlyValid({DateTime? now}) {
    if (!activo) return false;
    final ref = now ?? DateTime.now();
    if (fechaInicio != null && ref.isBefore(fechaInicio!)) return false;
    if (fechaFin != null && ref.isAfter(fechaFin!)) return false;
    if (limiteUsos > 0 && usosActuales >= limiteUsos) return false;
    return true;
  }

  bool isScheduled({DateTime? now}) {
    if (!activo) return false;
    final ref = now ?? DateTime.now();
    return fechaInicio != null && ref.isBefore(fechaInicio!);
  }

  bool isExpired({DateTime? now}) {
    final ref = now ?? DateTime.now();
    if (!activo) return true;
    if (fechaFin != null && ref.isAfter(fechaFin!)) return true;
    if (limiteUsos > 0 && usosActuales >= limiteUsos) return true;
    return false;
  }

  /// Etiqueta corta para badges sobre tarjetas de producto (ej. `-20%`, `2x1`, `3x2`, `-$5`).
  String get shortBadgeLabel {
    switch (tipoValor) {
      case '2x1':
        return '2x1';
      case '3x2':
        return '3x2';
      case 'monto_fijo':
        final clean = valor == valor.roundToDouble()
            ? valor.toStringAsFixed(0)
            : valor.toStringAsFixed(2);
        return '-\$$clean';
      case 'porcentaje':
      default:
        final pct = valor == valor.roundToDouble()
            ? valor.toStringAsFixed(0)
            : valor.toStringAsFixed(1);
        return '-$pct%';
    }
  }

  factory DiscountRule.fromMap(Map<String, dynamic> map) {
    final rawIds = map['aplica_a_ids'];
    final ids = rawIds is List
        ? rawIds.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[];

    return DiscountRule(
      id: map['id']?.toString() ?? '',
      tiendaId: map['tienda_id']?.toString() ?? '',
      nombre: map['nombre']?.toString() ?? 'Promoción',
      codigoCupon: map['codigo_cupon']?.toString().trim().isNotEmpty == true
          ? map['codigo_cupon'].toString().trim()
          : null,
      tipoAlcance: map['tipo_alcance']?.toString() ?? 'cupon',
      tipoValor: map['tipo_valor']?.toString() ?? 'porcentaje',
      valor: (map['valor'] as num?)?.toDouble() ?? 0.0,
      aplicaAIds: ids,
      montoMinimo: (map['monto_minimo'] as num?)?.toDouble() ?? 0.0,
      puntosRequeridos: (map['puntos_requeridos'] as num?)?.toInt() ?? 0,
      limiteUsos: (map['limite_usos'] as num?)?.toInt() ?? 0,
      usosActuales: (map['usos_actuales'] as num?)?.toInt() ?? 0,
      activo: map['activo'] != false,
      fechaInicio: DateTime.tryParse(map['fecha_inicio']?.toString() ?? ''),
      fechaFin: DateTime.tryParse(map['fecha_fin']?.toString() ?? ''),
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
    );
  }

  Map<String, dynamic> toPayload() => {
        'tienda_id': tiendaId,
        'nombre': nombre.trim(),
        'codigo_cupon':
            codigoCupon != null && codigoCupon!.trim().isNotEmpty
                ? codigoCupon!.trim().toUpperCase()
                : null,
        'tipo_alcance': tipoAlcance,
        'tipo_valor': tipoValor,
        'valor': isBundlePromo ? 0.0 : valor,
        'aplica_a_ids': aplicaAIds,
        'monto_minimo': montoMinimo,
        'puntos_requeridos': puntosRequeridos,
        'limite_usos': limiteUsos,
        'activo': activo,
        'fecha_inicio': (fechaInicio ?? DateTime.now()).toUtc().toIso8601String(),
        'fecha_fin': fechaFin?.toUtc().toIso8601String(),
      };
}

/// Resultado de evaluación de descuento para un producto en catálogo o detalle.
class ProductDiscountResult {
  final double originalPrice;
  final double finalPrice;
  final double savingsUsd;
  final String badgeLabel;
  final String promoName;
  final DiscountRule? rule;
  final bool isBundlePromo;

  const ProductDiscountResult({
    required this.originalPrice,
    required this.finalPrice,
    required this.savingsUsd,
    required this.badgeLabel,
    required this.promoName,
    this.rule,
    this.isBundlePromo = false,
  });

  bool get hasDiscount => rule != null && (savingsUsd > 0 || isBundlePromo);

  factory ProductDiscountResult.none(double price) => ProductDiscountResult(
        originalPrice: price,
        finalPrice: price,
        savingsUsd: 0.0,
        badgeLabel: '',
        promoName: '',
      );
}

/// Ítem ligero para calcular descuentos del carrito.
class CartPromoItem {
  final String productId;
  final double unitPrice;
  final int quantity;
  final List<String> categoryIds;

  const CartPromoItem({
    required this.productId,
    required this.unitPrice,
    required this.quantity,
    this.categoryIds = const [],
  });

  double get lineSubtotal => unitPrice * quantity;
}

/// Resumen de descuentos aplicados a un carrito o checkout.
class CartDiscountSummary {
  final double subtotalUsd;
  final double autoDiscountUsd;
  final double couponDiscountUsd;
  final List<String> appliedPromoNames;
  final DiscountRule? appliedCoupon;
  final String? couponError;

  const CartDiscountSummary({
    required this.subtotalUsd,
    this.autoDiscountUsd = 0.0,
    this.couponDiscountUsd = 0.0,
    this.appliedPromoNames = const [],
    this.appliedCoupon,
    this.couponError,
  });

  double get totalDiscountUsd =>
      (autoDiscountUsd + couponDiscountUsd).clamp(0.0, subtotalUsd);

  double get finalTotalUsd => (subtotalUsd - totalDiscountUsd).clamp(0.0, double.infinity);

  bool get hasAnyDiscount => totalDiscountUsd > 0;
}

/// Servicio central del Motor de Promociones y Descuentos (`public.reglas_descuento`).
class DiscountService {
  static final DiscountService instance = DiscountService._internal();
  DiscountService._internal();

  final Map<String, List<DiscountRule>> _activeCache = {};
  final Map<String, DateTime> _cacheTimestamps = {};
  static const Duration _cacheTtl = Duration(minutes: 5);

  /// Invalida la caché local de promociones de una tienda tras editar o crear reglas.
  void invalidateStoreCache(String storeId) {
    _activeCache.remove(storeId);
    _cacheTimestamps.remove(storeId);
  }

  /// Obtiene las reglas activas de una tienda (caché 5 min para proteger Egress).
  Future<List<DiscountRule>> getActiveRulesForStore(
    String storeId, {
    bool forceRefresh = false,
  }) async {
    if (storeId.trim().isEmpty) return [];

    if (!forceRefresh && _activeCache.containsKey(storeId)) {
      final ts = _cacheTimestamps[storeId];
      if (ts != null && DateTime.now().difference(ts) < _cacheTtl) {
        return _activeCache[storeId]!;
      }
    }

    try {
      final res = await SupaFlow.client
          .from('reglas_descuento')
          .select()
          .eq('tienda_id', storeId)
          .eq('activo', true)
          .order('created_at', ascending: false);

      final rules = (res as List)
          .map((e) => DiscountRule.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();

      _activeCache[storeId] = rules;
      _cacheTimestamps[storeId] = DateTime.now();
      return rules;
    } catch (e) {
      debugPrint('Error obteniendo reglas de descuento activas: $e');
      return _activeCache[storeId] ?? [];
    }
  }

  /// Obtiene TODAS las reglas de una tienda (activas, programadas y expiradas) para el panel admin.
  Future<List<DiscountRule>> getAllRulesForStore(String storeId) async {
    if (storeId.trim().isEmpty) return [];
    try {
      final res = await SupaFlow.client
          .from('reglas_descuento')
          .select()
          .eq('tienda_id', storeId)
          .order('created_at', ascending: false);

      return (res as List)
          .map((e) => DiscountRule.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (e) {
      debugPrint('Error cargando todas las promociones de tienda: $e');
      return [];
    }
  }

  /// Crea o actualiza una regla de promoción/descuento.
  Future<DiscountRule?> saveRule(DiscountRule rule) async {
    if (rule.tiendaId.trim().isEmpty) return null;
    try {
      final payload = rule.toPayload();
      Map<String, dynamic> row;
      if (rule.id.isNotEmpty) {
        row = await SupaFlow.client
            .from('reglas_descuento')
            .update(payload)
            .eq('id', rule.id)
            .eq('tienda_id', rule.tiendaId)
            .select()
            .single();
      } else {
        row = await SupaFlow.client
            .from('reglas_descuento')
            .insert(payload)
            .select()
            .single();
      }
      invalidateStoreCache(rule.tiendaId);
      return DiscountRule.fromMap(row);
    } catch (e) {
      debugPrint('Error guardando regla de descuento: $e');
      rethrow;
    }
  }

  /// Activa o pausa una promoción.
  Future<bool> toggleRuleActive({
    required String ruleId,
    required String storeId,
    required bool active,
  }) async {
    try {
      await SupaFlow.client
          .from('reglas_descuento')
          .update({'activo': active})
          .eq('id', ruleId)
          .eq('tienda_id', storeId);
      invalidateStoreCache(storeId);
      return true;
    } catch (e) {
      debugPrint('Error cambiando estado de promoción: $e');
      return false;
    }
  }

  /// Elimina una regla de descuento.
  Future<bool> deleteRule({
    required String ruleId,
    required String storeId,
  }) async {
    try {
      await SupaFlow.client
          .from('reglas_descuento')
          .delete()
          .eq('id', ruleId)
          .eq('tienda_id', storeId);
      invalidateStoreCache(storeId);
      return true;
    } catch (e) {
      debugPrint('Error eliminando regla de descuento: $e');
      return false;
    }
  }

  /// Verifica si una regla aplica al producto/usuario actual (sin requerir código de cupón).
  static bool ruleMatchesProduct({
    required DiscountRule rule,
    required String productId,
    required List<String> productCategoryIds,
    String? userId,
    int userLoyaltyPoints = 0,
    DateTime? now,
  }) {
    if (!rule.isCurrentlyValid(now: now)) return false;
    // Las reglas de cupón puro no descuentan automáticamente en catálogo (requieren código).
    if (rule.tipoAlcance == 'cupon') return false;

    switch (rule.tipoAlcance) {
      case 'tienda':
        return true;
      case 'producto':
        return rule.aplicaAIds.contains(productId);
      case 'categoria':
        if (rule.aplicaAIds.isEmpty || productCategoryIds.isEmpty) return false;
        return productCategoryIds.any((c) => rule.aplicaAIds.contains(c));
      case 'usuario':
        final matchesExplicitUser =
            userId != null && userId.isNotEmpty && rule.aplicaAIds.contains(userId);
        final matchesPoints =
            rule.puntosRequeridos > 0 && userLoyaltyPoints >= rule.puntosRequeridos;
        if (rule.aplicaAIds.isNotEmpty && rule.puntosRequeridos > 0) {
          return matchesExplicitUser || matchesPoints;
        }
        if (rule.aplicaAIds.isNotEmpty) return matchesExplicitUser;
        if (rule.puntosRequeridos > 0) return matchesPoints;
        return false;
      default:
        return false;
    }
  }

  /// Evalúa la mejor promoción visible para un producto individual (catálogo y PDP).
  static ProductDiscountResult evaluateProductPrice({
    required double originalPrice,
    required String productId,
    required List<String> productCategoryIds,
    required List<DiscountRule> rules,
    String? userId,
    int userLoyaltyPoints = 0,
    DateTime? now,
  }) {
    if (originalPrice <= 0 || rules.isEmpty) {
      return ProductDiscountResult.none(originalPrice);
    }

    DiscountRule? bestPriceRule;
    double bestSavings = 0.0;
    DiscountRule? bundleRule;

    for (final rule in rules) {
      if (!ruleMatchesProduct(
        rule: rule,
        productId: productId,
        productCategoryIds: productCategoryIds,
        userId: userId,
        userLoyaltyPoints: userLoyaltyPoints,
        now: now,
      )) {
        continue;
      }

      if (rule.isBundlePromo) {
        // Priorizar 2x1 sobre 3x2 si ambos aplican
        if (bundleRule == null || (rule.tipoValor == '2x1' && bundleRule.tipoValor != '2x1')) {
          bundleRule = rule;
        }
        continue;
      }

      double savings = 0.0;
      if (rule.tipoValor == 'porcentaje' && rule.valor > 0) {
        savings = double.parse((originalPrice * (rule.valor.clamp(0, 100) / 100.0)).toStringAsFixed(2));
      } else if (rule.tipoValor == 'monto_fijo' && rule.valor > 0) {
        savings = rule.valor.clamp(0.0, originalPrice);
      }

      if (savings > bestSavings) {
        bestSavings = savings;
        bestPriceRule = rule;
      }
    }

    if (bestPriceRule != null && bestSavings > 0) {
      final finalPrice = double.parse(
        (originalPrice - bestSavings).clamp(0.0, originalPrice).toStringAsFixed(2),
      );
      return ProductDiscountResult(
        originalPrice: originalPrice,
        finalPrice: finalPrice,
        savingsUsd: bestSavings,
        badgeLabel: bestPriceRule.shortBadgeLabel,
        promoName: bestPriceRule.nombre,
        rule: bestPriceRule,
        isBundlePromo: false,
      );
    }

    if (bundleRule != null) {
      return ProductDiscountResult(
        originalPrice: originalPrice,
        finalPrice: originalPrice,
        savingsUsd: 0.0,
        badgeLabel: bundleRule.shortBadgeLabel,
        promoName: bundleRule.nombre,
        rule: bundleRule,
        isBundlePromo: true,
      );
    }

    return ProductDiscountResult.none(originalPrice);
  }

  /// Calcula todos los descuentos automáticos (%, monto fijo, 2x1, 3x2, categoría, producto, VIP/puntos)
  /// y valida un cupón promocional opcional sobre un carrito completo.
  static CartDiscountSummary evaluateCartDiscounts({
    required List<CartPromoItem> items,
    required List<DiscountRule> rules,
    String? couponCode,
    String? userId,
    int userLoyaltyPoints = 0,
    DateTime? now,
  }) {
    final subtotal = items.fold<double>(0.0, (sum, i) => sum + i.lineSubtotal);
    if (items.isEmpty || subtotal <= 0) {
      return CartDiscountSummary(subtotalUsd: subtotal);
    }

    double autoDiscount = 0.0;
    final appliedNames = <String>{};

    for (final item in items) {
      double bestLineSavings = 0.0;
      String? bestLinePromoName;

      for (final rule in rules) {
        if (!ruleMatchesProduct(
          rule: rule,
          productId: item.productId,
          productCategoryIds: item.categoryIds,
          userId: userId,
          userLoyaltyPoints: userLoyaltyPoints,
          now: now,
        )) {
          continue;
        }
        if (rule.montoMinimo > 0 && subtotal < rule.montoMinimo) {
          continue;
        }

        double lineSavings = 0.0;
        switch (rule.tipoValor) {
          case 'porcentaje':
            lineSavings = item.lineSubtotal * (rule.valor.clamp(0, 100) / 100.0);
            break;
          case 'monto_fijo':
            lineSavings = (rule.valor * item.quantity).clamp(0.0, item.lineSubtotal);
            break;
          case '2x1':
            final freeUnits = item.quantity ~/ 2;
            lineSavings = freeUnits * item.unitPrice;
            break;
          case '3x2':
            final freeUnits = item.quantity ~/ 3;
            lineSavings = freeUnits * item.unitPrice;
            break;
        }

        if (lineSavings > bestLineSavings) {
          bestLineSavings = lineSavings;
          bestLinePromoName = rule.nombre;
        }
      }

      if (bestLineSavings > 0) {
        autoDiscount += double.parse(bestLineSavings.toStringAsFixed(2));
        if (bestLinePromoName != null && bestLinePromoName.isNotEmpty) {
          appliedNames.add(bestLinePromoName);
        }
      }
    }

    final remainingAfterAuto = (subtotal - autoDiscount).clamp(0.0, subtotal);

    double couponDiscount = 0.0;
    DiscountRule? matchedCoupon;
    String? couponError;

    final normalizedCode = couponCode?.trim().toUpperCase() ?? '';
    if (normalizedCode.isNotEmpty) {
      final candidate = rules.where((r) {
        final code = r.codigoCupon?.trim().toUpperCase() ?? '';
        return code == normalizedCode;
      }).firstOrNull;

      if (candidate == null) {
        couponError = 'Cupón no válido o inexistente en esta tienda.';
      } else if (!candidate.isCurrentlyValid(now: now)) {
        couponError = 'Este cupón ha expirado o alcanzó su límite de usos.';
      } else if (candidate.montoMinimo > 0 && subtotal < candidate.montoMinimo) {
        couponError =
            'Requiere una compra mínima de \$${candidate.montoMinimo.toStringAsFixed(2)}.';
      } else if (candidate.puntosRequeridos > 0 &&
          userLoyaltyPoints < candidate.puntosRequeridos) {
        couponError =
            'Requiere al menos ${candidate.puntosRequeridos} puntos de lealtad.';
      } else if (candidate.tipoAlcance == 'usuario' &&
          candidate.aplicaAIds.isNotEmpty &&
          (userId == null || !candidate.aplicaAIds.contains(userId))) {
        couponError = 'Este cupón es exclusivo para clientes seleccionados.';
      } else {
        matchedCoupon = candidate;
        if (candidate.tipoValor == 'porcentaje') {
          couponDiscount = double.parse(
            (remainingAfterAuto * (candidate.valor.clamp(0, 100) / 100.0))
                .toStringAsFixed(2),
          );
        } else if (candidate.tipoValor == 'monto_fijo') {
          couponDiscount = candidate.valor.clamp(0.0, remainingAfterAuto);
        } else if (candidate.tipoValor == '2x1') {
          for (final item in items) {
            couponDiscount += (item.quantity ~/ 2) * item.unitPrice;
          }
          couponDiscount = couponDiscount.clamp(0.0, remainingAfterAuto);
        } else if (candidate.tipoValor == '3x2') {
          for (final item in items) {
            couponDiscount += (item.quantity ~/ 3) * item.unitPrice;
          }
          couponDiscount = couponDiscount.clamp(0.0, remainingAfterAuto);
        }
        appliedNames.add('Cupón $normalizedCode');
      }
    }

    return CartDiscountSummary(
      subtotalUsd: double.parse(subtotal.toStringAsFixed(2)),
      autoDiscountUsd: double.parse(autoDiscount.toStringAsFixed(2)),
      couponDiscountUsd: double.parse(couponDiscount.toStringAsFixed(2)),
      appliedPromoNames: appliedNames.toList(),
      appliedCoupon: matchedCoupon,
      couponError: couponError,
    );
  }
}
