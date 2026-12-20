import 'package:flutter_test/flutter_test.dart';
import 'package:baul_pandora/backend/supabase/database/tables/pedidos.dart';
import 'package:baul_pandora/backend/supabase/database/tables/usuarios.dart';
import 'package:baul_pandora/flutter_flow/custom_functions.dart';
import 'package:baul_pandora/flutter_flow/nav/nav.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/user_service.dart';

void main() {
  group('Security Helpers & Redirect Validation', () {
    test('isSafeInternalRoute allows valid internal paths', () {
      expect(isSafeInternalRoute('/'), isTrue);
      expect(isSafeInternalRoute('/mainHomePage'), isTrue);
      expect(isSafeInternalRoute('/reset-password'), isTrue);
      expect(isSafeInternalRoute('/searchResults?q=zapatos'), isTrue);
    });

    test('isSafeInternalRoute rejects external, protocol-relative, and tampered checkout routes', () {
      expect(isSafeInternalRoute(null), isFalse);
      expect(isSafeInternalRoute(''), isFalse);
      expect(isSafeInternalRoute('https://evil.com/phish'), isFalse);
      expect(isSafeInternalRoute('javascript:alert(1)'), isFalse);
      expect(isSafeInternalRoute('//evil.com'), isFalse);
      expect(isSafeInternalRoute('/\\evil.com'), isFalse);
      expect(isSafeInternalRoute('/checkoutFullPage?totalPagado=0'), isFalse);
      expect(isSafeInternalRoute('/checkoutFullPage?bcvRate=1'), isFalse);
    });

    test('UserService.returnPath ignores unsafe redirect URLs', () {
      UserService.instance.returnPath = null;
      UserService.instance.returnPath = 'https://attacker.test/steal';
      expect(UserService.instance.returnPath, isNull);

      UserService.instance.returnPath = '//attacker.test';
      expect(UserService.instance.returnPath, isNull);

      UserService.instance.returnPath = '/mainFavorites';
      expect(UserService.instance.returnPath, equals('/mainFavorites'));

      UserService.instance.returnPath = null;
      expect(UserService.instance.returnPath, isNull);
    });

    test('sanitizePostgrestSearch strips operator injection characters', () {
      expect(
        sanitizePostgrestSearch('juan,email.neq.a,rol.eq.super_admin'),
        equals('juan email.neq.a rol.eq.super_admin'),
      );
      expect(
        sanitizePostgrestSearch('(%*test\\)'),
        equals('test'),
      );
      expect(
        sanitizePostgrestSearch('  María Pérez  '),
        equals('María Pérez'),
      );
    });

    test('generateRealUUID produces valid unique RFC 4122 v4 UUIDs', () {
      final uuidV4Regex = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      final generated = <String>{};
      for (var i = 0; i < 100; i++) {
        final id = generateRealUUID();
        expect(id, isNotNull);
        expect(uuidV4Regex.hasMatch(id!), isTrue, reason: 'Invalid UUIDv4: $id');
        generated.add(id);
      }
      expect(generated.length, equals(100));
    });
  });

  group('Schema Alignment & Role Models', () {
    test('UsuariosRow distinguishes super_admin, dueno_tienda, and cliente roles', () {
      final superAdmin = UsuariosRow({
        'id': 'u1',
        'rol': 'super_admin',
        'favorite_items': ['p1', 'p2'],
      });
      expect(superAdmin.isSuperAdmin, isTrue);
      expect(superAdmin.isStoreOwner, isTrue);
      expect(superAdmin.isAdmin, isTrue);
      expect(superAdmin.favoriteItems, equals(['p1', 'p2']));

      final owner = UsuariosRow({'id': 'u2', 'rol': 'dueno_tienda'});
      expect(owner.isSuperAdmin, isFalse);
      expect(owner.isStoreOwner, isTrue);
      expect(owner.isAdmin, isTrue);

      final client = UsuariosRow({'id': 'u3', 'rol': 'cliente'});
      expect(client.isSuperAdmin, isFalse);
      expect(client.isStoreOwner, isFalse);
      expect(client.isAdmin, isFalse);
    });

    test('PedidosRow maps live Postgres columns and legacy aliases consistently', () {
      final row = PedidosRow({
        'id': 'ord-1',
        'tienda_id': 'store-1',
        'cliente_id': 'client-1',
        'status': 'pendiente',
        'total_price': 49.50,
        'saldo_pendiente': 20.0,
        'paid_amount_usd': 29.50,
      });

      expect(row.tiendaId, equals('store-1'));
      expect(row.clienteId, equals('client-1'));
      expect(row.userId, equals('client-1'));
      expect(row.status, equals('pendiente'));
      expect(row.estado, equals('pendiente'));
      expect(row.totalPrice, equals(49.50));
      expect(row.total, equals(49.50));
      expect(row.saldoPendiente, equals(20.0));
      expect(row.paidAmountUsd, equals(29.50));
    });

    test('StoreData parses optional module flags (apartados, woo, shopify, ads)', () {
      final store = StoreData.fromMap({
        'id': 's-1',
        'dueno_id': 'owner-1',
        'nombre': 'Bottekia Demo',
        'slug': 'bottekia-demo',
        'color_primario': '#6366F1',
        'color_secundario': '#4F46E5',
        'moneda_principal': 'USD',
        'activa': true,
        'plan': 'pro',
        'permite_apartados': true,
        'woo_habilitado': true,
        'shopify_habilitado': false,
        'mostrar_anuncios': false,
        'config_apariencia': {'layout': 'boutique'},
      });

      expect(store.isPro, isTrue);
      expect(store.permiteApartados, isTrue);
      expect(store.wooHabilitado, isTrue);
      expect(store.shopifyHabilitado, isFalse);
      expect(store.mostrarAnuncios, isFalse);
      expect(store.configApariencia['layout'], equals('boutique'));
    });
  });
}
