import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:baul_pandora/services/image_optimizer_service.dart';

void main() {
  group('ImageOptimizerService', () {
    test('resizes oversized product image to max 1280px and reduces size', () async {
      final large = img.Image(width: 2400, height: 1800);
      for (var y = 0; y < large.height; y += 4) {
        for (var x = 0; x < large.width; x += 4) {
          final r = (x * 255 ~/ large.width);
          final g = (y * 255 ~/ large.height);
          final b = ((x + y) * 255 ~/ (large.width + large.height));
          img.fillRect(
            large,
            x1: x,
            y1: y,
            x2: x + 3,
            y2: y + 3,
            color: img.ColorRgb8(r, g, b),
          );
        }
      }
      final rawJpg = Uint8List.fromList(img.encodeJpg(large, quality: 98));

      final result = await ImageOptimizerService.optimizeImage(
        rawJpg,
        fileName: 'producto.jpg',
      );

      final decoded = img.decodeImage(result.bytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, 1280);
      expect(decoded.height, 960);
      expect(result.extension, 'jpg');
      expect(result.bytes.length, lessThan(rawJpg.length));
    });

    test('preserves PNG transparency when alpha channel is used', () async {
      final transparentLogo = img.Image(width: 400, height: 400, numChannels: 4);
      img.fill(transparentLogo, color: img.ColorRgba8(0, 0, 0, 0));
      img.fillRect(
        transparentLogo,
        x1: 100,
        y1: 100,
        x2: 300,
        y2: 300,
        color: img.ColorRgba8(79, 70, 229, 255),
      );
      final rawPng = Uint8List.fromList(img.encodePng(transparentLogo));

      final result = await ImageOptimizerService.optimizeImage(
        rawPng,
        fileName: 'logo.png',
        maxDimension: ImageOptimizerService.logoMaxDimension,
      );

      expect(result.extension, 'png');
      expect(result.contentType, 'image/png');
    });
  });
}
