import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:baul_pandora/pages/administracion/components/admin_cash_close_dialog.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';
import 'package:baul_pandora/services/team_service.dart';

void main() {
  group('TeamService RBAC & Max 2 Admins Rules', () {
    test('presets assign exact expected permissions for cajero and administrador', () {
      final cajero = TeamService.permissionsForPreset('cajero');
      expect(cajero['confirmar_pagos'], isTrue);
      expect(cajero['ver_metricas'], isTrue);
      expect(cajero['gestionar_productos'], isFalse);
      expect(cajero['gestionar_pagos_config'], isFalse);
      expect(cajero['gestionar_equipo'], isFalse);

      final admin = TeamService.permissionsForPreset('administrador');
      for (final key in kAllPermissionKeys) {
        expect(admin[key], isTrue, reason: 'Admin should have $key');
      }
    });

    test('enforces maximum of 2 store admins across active members and pending invites', () {
      final members = [
        const StoreMember(
          id: 'm1',
          tiendaId: 't1',
          usuarioId: 'u1',
          rolEtiqueta: 'administrador',
          permisos: {},
          activo: true,
          nombre: 'Admin 1',
          email: 'a1@test.com',
        ),
        const StoreMember(
          id: 'm2',
          tiendaId: 't1',
          usuarioId: 'u2',
          rolEtiqueta: 'cajero',
          permisos: {},
          activo: true,
          nombre: 'Cajero 1',
          email: 'c1@test.com',
        ),
      ];
      final invites = [
        const StoreInvitation(
          id: 'i1',
          tiendaId: 't1',
          emailInvitado: 'a2@test.com',
          rolEtiqueta: 'administrador',
          permisos: {},
          estado: 'pendiente',
        ),
      ];

      expect(TeamService.countAllocatedAdmins(members, []), 1);
      expect(TeamService.canAssignAdminRole(members, []), isTrue);

      expect(TeamService.countAllocatedAdmins(members, invites), 2);
      expect(TeamService.canAssignAdminRole(members, invites), isFalse);

      // Editing existing admin still counts as allowed for that same member
      expect(
        TeamService.canAssignAdminRole(members, invites, excludingMemberId: 'm1'),
        isTrue,
      );
    });

    test('validates invite emails properly', () {
      expect(TeamService.isValidEmail('cajero@bottekia.com'), isTrue);
      expect(TeamService.isValidEmail('not-an-email'), isFalse);
      expect(TeamService.isValidEmail('  '), isFalse);
    });
  });

  group('StoreData Appearance, Ads & Custom Domain Validation', () {
    test('parses layout_portada, banner texts, shipping rules, and Free vs Pro ad flag', () {
      final freeStore = StoreData.fromMap({
        'id': 's1',
        'dueno_id': 'u1',
        'nombre': 'Tienda Free',
        'slug': 'tienda-free',
        'plan': 'free',
        'mostrar_anuncios': true,
        'config_apariencia': {
          'layout_portada': 'boutique',
          'titulo_banner': 'Nueva Temporada',
          'subtitulo_banner': 'Envíos gratis',
          'mostrar_banner': true,
          'mostrar_categorias': false,
        },
        'reglas_envio': {
          'delivery_local': true,
          'envio_nacional': false,
          'retiro_tienda': true,
          'nota_envio': 'Entregas 9am-5pm',
        },
      });

      expect(freeStore.layoutPortada, 'boutique');
      expect(freeStore.tituloBanner, 'Nueva Temporada');
      expect(freeStore.mostrarCategorias, isFalse);
      expect(freeStore.shouldShowAds, isTrue);
      expect(freeStore.retiroTienda, isTrue);
      expect(freeStore.envioNacional, isFalse);

      final proStore = StoreData.fromMap({
        'id': 's2',
        'dueno_id': 'u1',
        'nombre': 'Tienda Pro',
        'slug': 'tienda-pro',
        'plan': 'pro',
        'mostrar_anuncios': true,
      });
      expect(proStore.isPro, isTrue);
      expect(proStore.shouldShowAds, isFalse);
      expect(proStore.layoutPortada, 'clasico');
    });

    test('validates custom domain names and rejects platform/invalid hosts', () {
      expect(StoreService.isValidDomainName('mitienda.com'), isTrue);
      expect(StoreService.isValidDomainName('https://www.mi-marca.com.ve/'), isTrue);
      expect(StoreService.isValidDomainName('bottekia.com'), isFalse);
      expect(StoreService.isValidDomainName('tienda.bottekia.com'), isFalse);
      expect(StoreService.isValidDomainName('192.168.1.1'), isFalse);
      expect(StoreService.isValidDomainName('no-tld'), isFalse);
    });
  });

  group('StoreThemeService Dark Mode Contrast', () {
    test('lifts very dark brand presets like Elegante Slate (#0F172A) for legibility', () {
      const darkSlate = Color(0xFF0F172A);
      final adjusted = StoreThemeService.adjustColorForDarkMode(darkSlate);
      expect(HSLColor.fromColor(adjusted).lightness, greaterThanOrEqualTo(0.62));

      const brightAccent = Color(0xFF38BDF8);
      expect(
        StoreThemeService.adjustColorForDarkMode(brightAccent),
        equals(brightAccent),
      );
    });
  });

  group('CashCloseSummary Daily Cashier Close', () {
    test('aggregates confirmed orders by payment method and builds WhatsApp summary', () {
      final date = DateTime(2026, 12, 29);
      final summary = CashCloseSummary.fromOrderMaps(date, [
        {'total_price': 25.50, 'datos_pago': {'tipo': 'Pago Móvil'}},
        {'total_price': 14.50, 'datos_pago': {'tipo': 'Pago Móvil'}},
        {'total_price': 60.00, 'datos_pago': {'tipo': 'Zelle'}},
      ]);

      expect(summary.totalOrders, 3);
      expect(summary.totalUsd, closeTo(100.00, 0.001));
      expect(summary.totalsByMethod['Pago Móvil'], closeTo(40.00, 0.001));
      expect(summary.countsByMethod['Pago Móvil'], 2);
      expect(summary.totalsByMethod['Zelle'], closeTo(60.00, 0.001));

      final text = summary.toShareableText('Boutique Sol');
      expect(text, contains('CUADRE DE CAJA — Boutique Sol'));
      expect(text, contains('\$100.00'));
      expect(text, contains('Pago Móvil: \$40.00 (2)'));
      expect(text, contains('Zelle: \$60.00 (1)'));
    });
  });
}
