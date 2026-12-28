import 'package:flutter_test/flutter_test.dart';
import 'package:baul_pandora/components/cached_product_image.dart';
import 'package:baul_pandora/pages/main_home_page/components/product_list_area.dart';
import 'package:baul_pandora/services/notification_service.dart';

void main() {
  group('Phase 4 — Egress, Image Cache & Realtime Safety', () {
    test('NotificationService stops listening and resets unread count safely', () {
      final svc = NotificationService.instance;
      svc.unreadCountNotifier.value = 5;
      svc.syncForUser(null);
      expect(svc.unreadCountNotifier.value, 0);
      expect(svc.listeningUserId, isNull);

      svc.unreadCountNotifier.value = 3;
      svc.syncForUser('   ');
      expect(svc.unreadCountNotifier.value, 0);
      expect(svc.listeningUserId, isNull);
    });

    test('bottekiaImageProvider returns null for empty URLs and caches non-empty URLs', () {
      expect(bottekiaImageProvider(null), isNull);
      expect(bottekiaImageProvider(''), isNull);
      expect(bottekiaImageProvider('   '), isNull);

      final provider = bottekiaImageProvider(
        'https://oxklenzljlffrlyoavag.supabase.co/storage/v1/object/public/images/test.webp',
        maxWidth: 200,
      );
      expect(provider, isNotNull);
      expect(provider!.maxWidth, 200);
    });

    test('Catalog lightweight projection excludes heavy non-card columns', () {
      expect(kCatalogCardColumns.contains('id'), isTrue);
      expect(kCatalogCardColumns.contains('tienda_id'), isTrue);
      expect(kCatalogCardColumns.contains('nombre'), isTrue);
      expect(kCatalogCardColumns.contains('precio'), isTrue);
      expect(kCatalogCardColumns.contains('image_path'), isTrue);
      expect(kCatalogCardColumns.contains('descripcion'), isFalse);
      expect(kCatalogCardColumns.contains('precio_costo'), isFalse);
      expect(kCatalogCardColumns.contains('atributos'), isFalse);
    });
  });
}
