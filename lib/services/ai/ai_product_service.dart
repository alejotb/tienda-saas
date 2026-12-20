import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;
import 'package:baul_pandora/backend/supabase/supabase.dart';

class AIProductService {
  static final AIProductService instance = AIProductService._internal();
  AIProductService._internal();

  static const _definedGeminiKey = String.fromEnvironment('GEMINI_API_KEY');
  static const _definedGeminiModel = String.fromEnvironment('GEMINI_MODEL');

  String _safeEnv(String key) {
    try {
      return dotenv.env[key] ?? '';
    } catch (_) {
      return '';
    }
  }

  String _getLocalFallbackApiKey() =>
      _definedGeminiKey.isNotEmpty ? _definedGeminiKey : _safeEnv('GEMINI_API_KEY');

  /// Analiza una imagen de producto a partir de su URL invocando la Edge Function segura.
  Future<Map<String, dynamic>?> analyzeProductImage(String imageUrl) async {
    try {
      final fnRes = await SupaFlow.client.functions.invoke(
        'ai-analyze-product',
        body: {'mode': 'analyze', 'image_url': imageUrl},
      );
      if (fnRes.status == 200 && fnRes.data is Map) {
        final payload = Map<String, dynamic>.from(fnRes.data as Map);
        if (payload['success'] == true && payload['data'] is Map) {
          return Map<String, dynamic>.from(payload['data'] as Map);
        }
      }
    } catch (e) {
      debugPrint('AIProductService: Edge Function fallback por URL: $e');
    }

    try {
      final imageResponse = await http.get(Uri.parse(imageUrl));
      if (imageResponse.statusCode != 200) return null;
      return await analyzeProductImageBytes(imageResponse.bodyBytes);
    } catch (e) {
      debugPrint('Error downloading image: $e');
      return null;
    }
  }

  /// Analiza bytes de imagen de producto: usa la Edge Function `ai-analyze-product`
  /// con auto-descubrimiento de modelos activos y rotación de claves en servidor.
  Future<Map<String, dynamic>?> analyzeProductImageBytes(List<int> imageBytes) async {
    // 1. Ruta principal segura: Supabase Edge Function (claves solo en servidor + modelos dinámicos)
    try {
      final fnRes = await SupaFlow.client.functions.invoke(
        'ai-analyze-product',
        body: {
          'mode': 'analyze',
          'image_base64': base64Encode(imageBytes),
          'mime_type': 'image/jpeg',
        },
      );
      if (fnRes.status == 200 && fnRes.data is Map) {
        final payload = Map<String, dynamic>.from(fnRes.data as Map);
        if (payload['success'] == true && payload['data'] is Map) {
          return Map<String, dynamic>.from(payload['data'] as Map);
        }
      }
    } catch (e) {
      debugPrint('AIProductService: Edge Function ai-analyze-product no disponible: $e');
    }

    // 2. Fallback opcional solo para entornos locales con clave dev
    final apiKey = _getLocalFallbackApiKey();
    if (apiKey.isEmpty) {
      return null;
    }

    try {
      final modelName = _definedGeminiModel.isNotEmpty
          ? _definedGeminiModel
          : (_safeEnv('GEMINI_MODEL').isNotEmpty
              ? _safeEnv('GEMINI_MODEL')
              : 'gemini-2.5-flash');
      final model = GenerativeModel(model: modelName, apiKey: apiKey);

      const promptText = '''
Analiza esta imagen de un producto comercial.
Enfócate EXCLUSIVAMENTE en el producto principal y enfocado, ignorando el fondo.
Devuelve JSON estricto:
{
  "nombre": "string",
  "descripcion": "string",
  "precio_estimado": 0.0,
  "categoria_sugerida": "string",
  "caracteristicas": ["string"]
}
Si no puedes encontrar algún dato, pon null. No añadas texto fuera del JSON.
''';

      final response = await model.generateContent([
        Content.multi([
          TextPart(promptText),
          DataPart('image/jpeg', Uint8List.fromList(imageBytes)),
        ])
      ]);

      if (response.text != null) {
        final cleanJson = response.text!
            .replaceAll('```json', '')
            .replaceAll('```', '')
            .trim();
        return jsonDecode(cleanJson) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('Error in AI product analysis fallback: $e');
      return null;
    }
  }

  /// Identifica palabras clave del producto en la imagen para buscarlo en el catálogo.
  Future<String?> identifyProductForSearch(List<int> imageBytes) async {
    // 1. Ruta principal segura: Supabase Edge Function
    try {
      final fnRes = await SupaFlow.client.functions.invoke(
        'ai-analyze-product',
        body: {
          'mode': 'search_keyword',
          'image_base64': base64Encode(imageBytes),
          'mime_type': 'image/jpeg',
        },
      );
      if (fnRes.status == 200 && fnRes.data is Map) {
        final payload = Map<String, dynamic>.from(fnRes.data as Map);
        final kw = payload['keyword']?.toString().trim();
        if (payload['success'] == true && kw != null && kw.isNotEmpty) {
          return kw;
        }
      }
    } catch (e) {
      debugPrint('AIProductService: Edge Function search fallback: $e');
    }

    // 2. Fallback opcional solo si existe clave dev local
    final apiKey = _getLocalFallbackApiKey();
    if (apiKey.isEmpty) {
      throw Exception('El servicio de IA no está disponible en este momento.');
    }

    final model = GenerativeModel(
      model: _definedGeminiModel.isNotEmpty ? _definedGeminiModel : 'gemini-2.5-flash',
      apiKey: apiKey,
    );

    const promptText =
        'Dime el nombre genérico, marca o modelo del producto principal y enfocado en la imagen para buscarlo en una base de datos. Enfócate SOLO en el objeto principal, ignorando el fondo. Sé muy breve, máximo 3 a 5 palabras, sin signos de puntuación.';

    final response = await model.generateContent([
      Content.multi([
        TextPart(promptText),
        DataPart('image/jpeg', Uint8List.fromList(imageBytes)),
      ])
    ]);

    return response.text?.trim();
  }
}
