import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

class OptimizedImageResult {
  const OptimizedImageResult({
    required this.bytes,
    required this.extension,
    required this.contentType,
  });

  final Uint8List bytes;
  final String extension;
  final String contentType;
}

class ImageOptimizerService {
  ImageOptimizerService._();

  static const int productMaxDimension = 1280;
  static const int logoMaxDimension = 800;
  static const int bannerMaxDimension = 1600;
  static const int highQualityJpeg = 88;

  static bool isImagePath(String pathOrName) {
    final lower = pathOrName.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
  }

  /// Optimiza una imagen manteniendo alta nitidez visual (calidad JPEG 88,
  /// preservando transparencia si es un PNG con canal alfa) para reducir
  /// drásticamente el consumo de Storage y Egress.
  static Future<OptimizedImageResult> optimizeImage(
    Uint8List inputBytes, {
    required String fileName,
    int maxDimension = productMaxDimension,
    int jpegQuality = highQualityJpeg,
  }) async {
    if (!isImagePath(fileName) || inputBytes.isEmpty) {
      return OptimizedImageResult(
        bytes: inputBytes,
        extension: _extOf(fileName),
        contentType: _mimeOf(fileName),
      );
    }

    try {
      final result = await compute(
        _optimizeInIsolate,
        _OptimizeParams(
          bytes: inputBytes,
          fileName: fileName,
          maxDimension: maxDimension,
          jpegQuality: jpegQuality,
        ),
      );
      return result;
    } catch (_) {
      return OptimizedImageResult(
        bytes: inputBytes,
        extension: _extOf(fileName),
        contentType: _mimeOf(fileName),
      );
    }
  }

  static OptimizedImageResult _optimizeInIsolate(_OptimizeParams params) {
    final decoded = img.decodeImage(params.bytes);
    if (decoded == null) {
      return OptimizedImageResult(
        bytes: params.bytes,
        extension: _extOf(params.fileName),
        contentType: _mimeOf(params.fileName),
      );
    }

    // Orientar según EXIF antes de remover metadatos
    var processed = img.bakeOrientation(decoded);

    // Redimensionar solo si supera maxDimension (mantiene relación de aspecto)
    if (processed.width > params.maxDimension ||
        processed.height > params.maxDimension) {
      if (processed.width >= processed.height) {
        processed = img.copyResize(
          processed,
          width: params.maxDimension,
          interpolation: img.Interpolation.cubic,
        );
      } else {
        processed = img.copyResize(
          processed,
          height: params.maxDimension,
          interpolation: img.Interpolation.cubic,
        );
      }
    }

    final preserveAlpha =
        _extOf(params.fileName) == 'png' && _hasRealTransparency(processed);

    late final Uint8List encoded;
    late final String outExt;
    late final String outMime;

    if (preserveAlpha) {
      encoded = Uint8List.fromList(img.encodePng(processed, level: 6));
      outExt = 'png';
      outMime = 'image/png';
    } else {
      encoded = Uint8List.fromList(
        img.encodeJpg(processed, quality: params.jpegQuality),
      );
      outExt = 'jpg';
      outMime = 'image/jpeg';
    }

    // Si no hubo ahorro real de peso (ej. PNG plano muy comprimido), conservar original
    if (encoded.length >= params.bytes.length) {
      return OptimizedImageResult(
        bytes: params.bytes,
        extension: _extOf(params.fileName),
        contentType: _mimeOf(params.fileName),
      );
    }

    return OptimizedImageResult(
      bytes: encoded,
      extension: outExt,
      contentType: outMime,
    );
  }

  static bool _hasRealTransparency(img.Image image) {
    if (!image.hasAlpha) return false;
    final stepX = (image.width / 32).ceil().clamp(1, image.width);
    final stepY = (image.height / 32).ceil().clamp(1, image.height);
    for (var y = 0; y < image.height; y += stepY) {
      for (var x = 0; x < image.width; x += stepX) {
        if (image.getPixel(x, y).a < 250) {
          return true;
        }
      }
    }
    return false;
  }

  static String _extOf(String fileName) {
    final idx = fileName.lastIndexOf('.');
    if (idx == -1 || idx == fileName.length - 1) return 'jpg';
    return fileName.substring(idx + 1).toLowerCase();
  }

  static String _mimeOf(String fileName) {
    switch (_extOf(fileName)) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'jpg':
      case 'jpeg':
      default:
        return 'image/jpeg';
    }
  }
}

class _OptimizeParams {
  const _OptimizeParams({
    required this.bytes,
    required this.fileName,
    required this.maxDimension,
    required this.jpegQuality,
  });

  final Uint8List bytes;
  final String fileName;
  final int maxDimension;
  final int jpegQuality;
}
