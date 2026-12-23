import 'package:flutter_test/flutter_test.dart';
import 'package:baul_pandora/services/bulk_import_service.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/whatsapp_order_service.dart';

void main() {
  group('StoreService URL & Custom Domain Helpers', () {
    test('buildPublicStoreUrl returns canonical /t/<slug> URL by default', () {
      expect(
        StoreService.buildPublicStoreUrl('Modas-Express'),
        'https://bottekia.com/t/modas-express',
      );
    });

    test('buildPublicStoreUrl prefers custom domain when active', () {
      expect(
        StoreService.buildPublicStoreUrl(
          'modas-express',
          customDomain: 'https://modasexpress.com/',
        ),
        'https://modasexpress.com',
      );
    });

    test('buildPublicProductUrl builds shareable product link', () {
      expect(
        StoreService.buildPublicProductUrl('mi-tienda', 'prod-123'),
        'https://bottekia.com/t/mi-tienda/p/prod-123',
      );
      expect(
        StoreService.buildPublicProductUrl(
          'mi-tienda',
          'prod-123',
          customDomain: 'mitienda.com',
        ),
        'https://mitienda.com/t/mi-tienda/p/prod-123',
      );
    });

    test('isCustomStoreHost distinguishes platform/local hosts from custom domains', () {
      expect(StoreService.isCustomStoreHost('bottekia.com'), isFalse);
      expect(StoreService.isCustomStoreHost('www.bottekia.com'), isFalse);
      expect(StoreService.isCustomStoreHost('tiendas.bottekia.com'), isFalse);
      expect(StoreService.isCustomStoreHost('localhost'), isFalse);
      expect(StoreService.isCustomStoreHost('127.0.0.1'), isFalse);
      expect(StoreService.isCustomStoreHost('192.168.1.10'), isFalse);
      expect(StoreService.isCustomStoreHost(''), isFalse);

      expect(StoreService.isCustomStoreHost('mitienda.com'), isTrue);
      expect(StoreService.isCustomStoreHost('www.zapateria-caracas.com.ve'), isTrue);
      expect(StoreService.isCustomStoreHost('shop.mimarca.io'), isTrue);
    });
  });

  group('StorePaymentMethod Normalization & Matching', () {
    test('normalizes Pago Móvil, Pay Pal, Binance, Zelle, Transferencia consistently', () {
      expect(StorePaymentMethod.normalizePaymentType('Pago Movil'), 'pago_movil');
      expect(StorePaymentMethod.normalizePaymentType('Pago Móvil'), 'pago_movil');
      expect(StorePaymentMethod.normalizePaymentType('pago_movil'), 'pago_movil');
      expect(StorePaymentMethod.normalizePaymentType('Pay Pal'), 'paypal');
      expect(StorePaymentMethod.normalizePaymentType('PayPal'), 'paypal');
      expect(StorePaymentMethod.normalizePaymentType('Binance Pay'), 'binance');
      expect(StorePaymentMethod.normalizePaymentType('Zelle'), 'zelle');
      expect(StorePaymentMethod.normalizePaymentType('Transferencia Bancaria'), 'transferencia');
      expect(StorePaymentMethod.normalizePaymentType('Efectivo'), 'efectivo');
    });

    test('matchesPaymentType links UI dropdown labels to DB method types', () {
      const pm = StorePaymentMethod(
        tiendaId: 'store-1',
        tipo: 'pago_movil',
        etiqueta: 'Pago Móvil Mercantil',
        banco: 'Mercantil',
      );
      expect(pm.matchesPaymentType('Pago Movil'), isTrue);
      expect(pm.matchesPaymentType('Pago Móvil'), isTrue);
      expect(pm.matchesPaymentType('Binance'), isFalse);
    });
  });

  group('BulkImportService Flexible Numeric Parsers', () {
    test('parses standard, US thousands, EU/Latin thousands, and currency-prefixed prices', () {
      expect(BulkImportService.parseFlexiblePrice('19.99'), 19.99);
      expect(BulkImportService.parseFlexiblePrice('1,250.50'), 1250.50);
      expect(BulkImportService.parseFlexiblePrice('1.250,50'), 1250.50);
      expect(BulkImportService.parseFlexiblePrice(r'$ 1,250.50'), 1250.50);
      expect(BulkImportService.parseFlexiblePrice('Bs. 45,50'), 45.50);
      expect(BulkImportService.parseFlexiblePrice('1,250'), 1250.0);
      expect(BulkImportService.parseFlexiblePrice('1.250.000'), 1250000.0);
      expect(BulkImportService.parseFlexiblePrice(25), 25.0);
    });

    test('rejects negative and malformed prices', () {
      expect(BulkImportService.parseFlexiblePrice('-10.50'), isNull);
      expect(BulkImportService.parseFlexiblePrice(-5), isNull);
      expect(BulkImportService.parseFlexiblePrice('(15.00)'), isNull);
      expect(BulkImportService.parseFlexiblePrice('abc'), isNull);
    });

    test('parses non-negative stock and rejects negatives', () {
      expect(BulkImportService.parseNonNegativeStock('15'), 15);
      expect(BulkImportService.parseNonNegativeStock('1,000'), 1000);
      expect(BulkImportService.parseNonNegativeStock('0'), 0);
      expect(BulkImportService.parseNonNegativeStock('-3'), isNull);
      expect(BulkImportService.parseNonNegativeStock(-1), isNull);
    });
  });

  group('WhatsAppOrderService Phone Validation', () {
    test('rejects empty and hardcoded placeholder phone numbers', () {
      final svc = WhatsAppOrderService.instance;
      expect(svc.hasValidWhatsAppPhone(null), isFalse);
      expect(svc.hasValidWhatsAppPhone(''), isFalse);
      expect(svc.hasValidWhatsAppPhone('584120000000'), isFalse);
      expect(svc.hasValidWhatsAppPhone('0412-000-0000'), isFalse);
      expect(svc.hasValidWhatsAppPhone('12345'), isFalse);
      expect(svc.hasValidWhatsAppPhone('04141234567'), isTrue);
      expect(svc.cleanPhoneNumber('0414-123-4567'), '584141234567');
    });
  });
}
