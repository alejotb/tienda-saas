import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/pages/administracion/components/admin_shell.dart';
import 'package:baul_pandora/services/discount_service.dart';
import 'package:baul_pandora/services/exchange_rate_service.dart';
import 'package:baul_pandora/services/store_service.dart';

void main() {
  group('Motor de Promociones y Descuentos (DiscountService)', () {
    final now = DateTime.utc(2027, 1, 15, 12, 0);

    test('evalúa descuento porcentual de tienda y calcula ahorro y badge', () {
      final rule = DiscountRule(
        id: 'r1',
        tiendaId: 't1',
        nombre: 'Promo Enero',
        tipoAlcance: 'tienda',
        tipoValor: 'porcentaje',
        valor: 20,
        activo: true,
      );

      final res = DiscountService.evaluateProductPrice(
        originalPrice: 50.0,
        productId: 'p1',
        productCategoryIds: const ['cat-1'],
        rules: [rule],
        now: now,
      );

      expect(res.hasDiscount, isTrue);
      expect(res.finalPrice, closeTo(40.0, 0.001));
      expect(res.savingsUsd, closeTo(10.0, 0.001));
      expect(res.badgeLabel, '-20%');
    });

    test('filtra correctamente por categoría y por producto específico', () {
      final catRule = DiscountRule(
        id: 'r-cat',
        tiendaId: 't1',
        nombre: 'Navidad Calzado',
        tipoAlcance: 'categoria',
        tipoValor: 'porcentaje',
        valor: 15,
        aplicaAIds: const ['cat-zapatos'],
        activo: true,
      );
      final prodRule = DiscountRule(
        id: 'r-prod',
        tiendaId: 't1',
        nombre: 'Oferta Relámpago',
        tipoAlcance: 'producto',
        tipoValor: 'monto_fijo',
        valor: 8,
        aplicaAIds: const ['p-vip'],
        activo: true,
      );

      final noMatch = DiscountService.evaluateProductPrice(
        originalPrice: 30.0,
        productId: 'p-otro',
        productCategoryIds: const ['cat-ropa'],
        rules: [catRule, prodRule],
        now: now,
      );
      expect(noMatch.hasDiscount, isFalse);
      expect(noMatch.finalPrice, 30.0);

      final matchCat = DiscountService.evaluateProductPrice(
        originalPrice: 40.0,
        productId: 'p-zapato-1',
        productCategoryIds: const ['cat-zapatos'],
        rules: [catRule, prodRule],
        now: now,
      );
      expect(matchCat.hasDiscount, isTrue);
      expect(matchCat.finalPrice, closeTo(34.0, 0.001));

      final matchProd = DiscountService.evaluateProductPrice(
        originalPrice: 40.0,
        productId: 'p-vip',
        productCategoryIds: const ['cat-ropa'],
        rules: [catRule, prodRule],
        now: now,
      );
      expect(matchProd.hasDiscount, isTrue);
      expect(matchProd.finalPrice, closeTo(32.0, 0.001));
      expect(matchProd.badgeLabel, '-\$8');
    });

    test('respeta fechas de temporada (programada, vigente, vencida)', () {
      final futureRule = DiscountRule(
        id: 'r-fut',
        tiendaId: 't1',
        nombre: 'Navidad Futura',
        tipoAlcance: 'tienda',
        tipoValor: 'porcentaje',
        valor: 25,
        fechaInicio: now.add(const Duration(days: 5)),
        activo: true,
      );
      final expiredRule = DiscountRule(
        id: 'r-exp',
        tiendaId: 't1',
        nombre: 'Black Friday Pasado',
        tipoAlcance: 'tienda',
        tipoValor: 'porcentaje',
        valor: 30,
        fechaInicio: now.subtract(const Duration(days: 20)),
        fechaFin: now.subtract(const Duration(days: 2)),
        activo: true,
      );

      expect(futureRule.isScheduled(now: now), isTrue);
      expect(futureRule.isCurrentlyValid(now: now), isFalse);
      expect(expiredRule.isExpired(now: now), isTrue);
      expect(expiredRule.isCurrentlyValid(now: now), isFalse);

      final res = DiscountService.evaluateProductPrice(
        originalPrice: 100.0,
        productId: 'p1',
        productCategoryIds: const [],
        rules: [futureRule, expiredRule],
        now: now,
      );
      expect(res.hasDiscount, isFalse);
    });

    test('calcula promociones 2x1 y 3x2 en carrito correctamente', () {
      final rule2x1 = DiscountRule(
        id: 'r-2x1',
        tiendaId: 't1',
        nombre: '2x1 Camisas',
        tipoAlcance: 'categoria',
        tipoValor: '2x1',
        aplicaAIds: const ['cat-camisas'],
        activo: true,
      );
      final rule3x2 = DiscountRule(
        id: 'r-3x2',
        tiendaId: 't1',
        nombre: '3x2 Medias',
        tipoAlcance: 'producto',
        tipoValor: '3x2',
        aplicaAIds: const ['p-medias'],
        activo: true,
      );

      // 2 camisas de $20 => 1 gratis ($20 de descuento)
      // 3 medias de $10 => 1 gratis ($10 de descuento)
      final summary = DiscountService.evaluateCartDiscounts(
        items: const [
          CartPromoItem(
            productId: 'p-camisa',
            unitPrice: 20.0,
            quantity: 2,
            categoryIds: ['cat-camisas'],
          ),
          CartPromoItem(
            productId: 'p-medias',
            unitPrice: 10.0,
            quantity: 3,
            categoryIds: ['cat-accesorios'],
          ),
        ],
        rules: [rule2x1, rule3x2],
        now: now,
      );

      expect(summary.subtotalUsd, closeTo(70.0, 0.001));
      expect(summary.autoDiscountUsd, closeTo(30.0, 0.001));
      expect(summary.finalTotalUsd, closeTo(40.0, 0.001));
    });

    test('valida cupones (case-insensitive, monto mínimo, límite de usos)', () {
      final coupon = DiscountRule(
        id: 'r-cup',
        tiendaId: 't1',
        nombre: 'Bienvenida 10%',
        codigoCupon: 'BOTTEKIA10',
        tipoAlcance: 'cupon',
        tipoValor: 'porcentaje',
        valor: 10,
        montoMinimo: 50,
        limiteUsos: 100,
        usosActuales: 5,
        activo: true,
      );

      // Debajo del mínimo ($30 < $50)
      final belowMin = DiscountService.evaluateCartDiscounts(
        items: const [
          CartPromoItem(productId: 'p1', unitPrice: 30.0, quantity: 1),
        ],
        rules: [coupon],
        couponCode: 'bottekia10',
        now: now,
      );
      expect(belowMin.couponDiscountUsd, 0.0);
      expect(belowMin.couponError, isNotNull);

      // Cumple el mínimo ($60 >= $50)
      final valid = DiscountService.evaluateCartDiscounts(
        items: const [
          CartPromoItem(productId: 'p1', unitPrice: 60.0, quantity: 1),
        ],
        rules: [coupon],
        couponCode: '  bottekia10 ',
        now: now,
      );
      expect(valid.couponError, isNull);
      expect(valid.appliedCoupon?.id, 'r-cup');
      expect(valid.couponDiscountUsd, closeTo(6.0, 0.001));
      expect(valid.finalTotalUsd, closeTo(54.0, 0.001));

      // Código inexistente
      final invalid = DiscountService.evaluateCartDiscounts(
        items: const [
          CartPromoItem(productId: 'p1', unitPrice: 60.0, quantity: 1),
        ],
        rules: [coupon],
        couponCode: 'NOEXISTE',
        now: now,
      );
      expect(invalid.couponError, isNotNull);
      expect(invalid.couponDiscountUsd, 0.0);
    });

    test('aplica descuentos VIP a usuario específico y por puntos de lealtad', () {
      final vipUserRule = DiscountRule(
        id: 'r-vip',
        tiendaId: 't1',
        nombre: 'Descuento Cliente VIP',
        tipoAlcance: 'usuario',
        tipoValor: 'porcentaje',
        valor: 25,
        aplicaAIds: const ['user-vip-1'],
        activo: true,
      );
      final pointsRule = DiscountRule(
        id: 'r-pts',
        tiendaId: 't1',
        nombre: 'Club +200 Puntos',
        tipoAlcance: 'usuario',
        tipoValor: 'porcentaje',
        valor: 15,
        puntosRequeridos: 200,
        activo: true,
      );

      final guestRes = DiscountService.evaluateProductPrice(
        originalPrice: 100.0,
        productId: 'p1',
        productCategoryIds: const [],
        rules: [vipUserRule, pointsRule],
        userId: null,
        userLoyaltyPoints: 0,
        now: now,
      );
      expect(guestRes.hasDiscount, isFalse);

      final vipRes = DiscountService.evaluateProductPrice(
        originalPrice: 100.0,
        productId: 'p1',
        productCategoryIds: const [],
        rules: [vipUserRule, pointsRule],
        userId: 'user-vip-1',
        userLoyaltyPoints: 50,
        now: now,
      );
      expect(vipRes.hasDiscount, isTrue);
      expect(vipRes.finalPrice, closeTo(75.0, 0.001));

      final loyalRes = DiscountService.evaluateProductPrice(
        originalPrice: 100.0,
        productId: 'p1',
        productCategoryIds: const [],
        rules: [vipUserRule, pointsRule],
        userId: 'user-normal',
        userLoyaltyPoints: 250,
        now: now,
      );
      expect(loyalRes.hasDiscount, isTrue);
      expect(loyalRes.finalPrice, closeTo(85.0, 0.001));
    });
  });

  group('StoreData: Portada Reordenable, Tasa BCV y Reglas de Apartado', () {
    test('retorna 8 secciones por defecto y garantiza que catalogo siempre sea visible', () {
      final legacyStore = StoreData.fromMap({
        'id': 's1',
        'dueno_id': 'u1',
        'nombre': 'Tienda Demo',
        'slug': 'tienda-demo',
        'config_apariencia': <String, dynamic>{},
      });

      expect(legacyStore.seccionesPortada.length, kStorefrontBlockIds.length);
      expect(
        legacyStore.seccionesPortada.firstWhere((s) => s.id == 'catalogo').visible,
        isTrue,
      );
      expect(legacyStore.tasaModo, 'bcv');
      expect(legacyStore.mostrarDobleMoneda, isTrue);
      expect(legacyStore.apartadoReservaMinima, 2.0);
      expect(legacyStore.apartadoPlazoDias, 7);
    });

    test('respeta orden personalizado guardado y fuerza catalogo visible', () {
      final customStore = StoreData.fromMap({
        'id': 's2',
        'dueno_id': 'u1',
        'nombre': 'Moda CCS',
        'slug': 'moda-ccs',
        'config_apariencia': {
          'tasa_modo': 'manual',
          'tasa_manual': 48.5,
          'mostrar_doble_moneda': true,
          'apartado_reserva_minima': 10.0,
          'apartado_plazo_dias': 30,
          'secciones_portada': [
            {'id': 'buscador', 'visible': true},
            {'id': 'catalogo', 'visible': false}, // Debe forzarse a true
            {'id': 'hero_banner', 'visible': false},
          ],
        },
      });

      expect(customStore.seccionesPortada[0].id, 'buscador');
      expect(customStore.seccionesPortada[1].id, 'catalogo');
      expect(customStore.seccionesPortada[1].visible, isTrue);
      expect(customStore.seccionesPortada[2].id, 'hero_banner');
      expect(customStore.seccionesPortada[2].visible, isFalse);
      expect(customStore.tasaModo, 'manual');
      expect(customStore.tasaManual, 48.5);
      expect(customStore.apartadoReservaMinima, 10.0);
      expect(customStore.apartadoPlazoDias, 30);
    });

    test('presets de portada generan listas válidas con todos los bloques', () {
      for (final preset in const ['boutique', 'express', 'minimalista', 'default']) {
        final list = storefrontPresetSections(preset);
        expect(list.length, kStorefrontBlockIds.length);
        expect(list.any((s) => s.id == 'catalogo' && s.visible), isTrue);
      }
    });
  });

  group('ExchangeRateService y Doble Moneda (Opción 2A)', () {
    test('usa BCV oficial por defecto y solo aplica manual si la tienda lo activó', () {
      final bcvStore = StoreData.fromMap({
        'id': 's-bcv',
        'dueno_id': 'u1',
        'nombre': 'BCV Store',
        'slug': 'bcv-store',
        'config_apariencia': {'tasa_modo': 'bcv', 'tasa_manual': 99.0},
      });
      final manualStore = StoreData.fromMap({
        'id': 's-man',
        'dueno_id': 'u1',
        'nombre': 'Manual Store',
        'slug': 'manual-store',
        'config_apariencia': {'tasa_modo': 'manual', 'tasa_manual': 52.25},
      });
      final invalidManualStore = StoreData.fromMap({
        'id': 's-inv',
        'dueno_id': 'u1',
        'nombre': 'Invalid Manual',
        'slug': 'invalid-manual',
        'config_apariencia': {'tasa_modo': 'manual', 'tasa_manual': 0},
      });

      expect(
        ExchangeRateService.resolveEffectiveRateSync(store: bcvStore, bcvRate: 45.0),
        45.0,
      );
      expect(
        ExchangeRateService.resolveEffectiveRateSync(store: manualStore, bcvRate: 45.0),
        52.25,
      );
      expect(
        ExchangeRateService.resolveEffectiveRateSync(store: invalidManualStore, bcvRate: 45.0),
        45.0,
      );
    });

    test('formatea USD, VES y tasa correctamente', () {
      expect(ExchangeRateService.formatUsd(48.5), '\$48.50');
      expect(ExchangeRateService.formatVes(10.0, 50.0), contains('Bs.'));
      expect(ExchangeRateService.formatVes(10.0, 0.0), '');
      expect(ExchangeRateService.formatRate(0.0), '--');
    });
  });

  group('Stitch Design System & AdminShell', () {
    test('DarkModeTheme distingue superficie de tarjetas (secondaryBackground != primaryBackground)', () {
      final dark = DarkModeTheme();
      final light = LightModeTheme();

      expect(dark.secondaryBackground, isNot(equals(dark.primaryBackground)));
      expect(light.primaryBackground, const Color(0xFFF8FAFC));
      expect(light.secondaryBackground, const Color(0xFFFFFFFF));
      expect(light.platformPrimary, const Color(0xFF4F46E5));
      expect(dark.platformPrimary, const Color(0xFF818CF8));
    });

    test('adminSectionFromKey resuelve todas las secciones del panel unificado', () {
      expect(adminSectionFromKey('resumen'), AdminSection.resumen);
      expect(adminSectionFromKey('pagos'), AdminSection.pagos);
      expect(adminSectionFromKey('despachos'), AdminSection.despachos);
      expect(adminSectionFromKey('productos'), AdminSection.productos);
      expect(adminSectionFromKey('promociones'), AdminSection.promociones);
      expect(adminSectionFromKey('portada'), AdminSection.portada);
      expect(adminSectionFromKey('pagosBcv'), AdminSection.pagosBcv);
      expect(adminSectionFromKey('equipo'), AdminSection.equipo);
      expect(adminSectionFromKey('dominio'), AdminSection.dominio);
      expect(adminSectionFromKey('integraciones'), AdminSection.integraciones);
      expect(adminSectionFromKey('planes'), AdminSection.planes);
      expect(adminSectionFromKey('auditoria'), AdminSection.auditoria);
    });
  });
}
