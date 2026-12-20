import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;
import 'package:baul_pandora/backend/supabase/supabase.dart';

class GeminiVisionService {
  static final GeminiVisionService instance = GeminiVisionService._internal();
  GeminiVisionService._internal();

  static const _definedGeminiKeys = String.fromEnvironment('GEMINI_API_KEYS');
  static const _definedGeminiKey = String.fromEnvironment('GEMINI_API_KEY');
  static const _definedOpenRouterKey = String.fromEnvironment('OPENROUTER_API_KEY');
  static const _definedGeminiModel = String.fromEnvironment('GEMINI_MODEL');

  String _safeEnv(String key) {
    try {
      return dotenv.env[key] ?? '';
    } catch (_) {
      return '';
    }
  }

  List<String> _getLocalGeminiApiKeys() {
    final rawKeys = _definedGeminiKeys.isNotEmpty
        ? _definedGeminiKeys
        : (_definedGeminiKey.isNotEmpty
            ? _definedGeminiKey
            : (_safeEnv('GEMINI_API_KEYS').isNotEmpty
                ? _safeEnv('GEMINI_API_KEYS')
                : _safeEnv('GEMINI_API_KEY')));
    return rawKeys
        .split(',')
        .map((k) => k.trim())
        .where((k) => k.isNotEmpty)
        .toList();
  }

  Future<Map<String, dynamic>?> analyzePaymentProof(String imageUrl) async {
    // 1. Ruta principal segura: Supabase Edge Function con descubrimiento dinámico de modelos
    try {
      final fnRes = await SupaFlow.client.functions.invoke(
        'ai-verify-payment',
        body: {'image_url': imageUrl},
      );
      if (fnRes.status == 200 && fnRes.data is Map) {
        final payload = Map<String, dynamic>.from(fnRes.data as Map);
        if (payload['success'] == true && payload['data'] is Map) {
          return Map<String, dynamic>.from(payload['data'] as Map);
        }
      }
    } catch (e) {
      debugPrint('GeminiVisionService: Edge Function ai-verify-payment falló: $e');
    }

    // 2. Fallback opcional solo si hay claves configuradas localmente (entornos dev)
    final apiKeys = _getLocalGeminiApiKeys();
    final openRouterKey = (_definedOpenRouterKey.isNotEmpty
            ? _definedOpenRouterKey
            : _safeEnv('OPENROUTER_API_KEY'))
        .trim();

    if (apiKeys.isEmpty && openRouterKey.isEmpty) {
      throw Exception('API_ERROR: servicio de verificación IA no disponible');
    }

    try {
      final primaryModel = _definedGeminiModel.isNotEmpty
          ? _definedGeminiModel
          : (_safeEnv('GEMINI_MODEL').isNotEmpty
              ? _safeEnv('GEMINI_MODEL')
              : 'gemini-2.5-flash');
      final modelsToTry = <String>{
        primaryModel,
        'gemini-2.5-flash',
        'gemini-2.5-flash-lite',
        'gemini-flash-latest',
      }.toList();

      final response = await http
          .get(Uri.parse(imageUrl))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw Exception('Error al descargar la imagen: ${response.statusCode}');
      }
      final imageBytes = response.bodyBytes;

      const promptText = '''
Actúa como un auditor bancario estricto. Analiza la imagen y determina si es un comprobante de pago o transferencia financiero legítimo (Pago Móvil, Transferencia Bancaria, Binance Pay, PayPal, Zelle, Zinli, etc.).
Devuelve EXCLUSIVAMENTE un objeto JSON válido con:
{
  "es_comprobante": true/false,
  "valido": true/false,
  "motivo": "string",
  "tipo_pago": "pago_movil|binance|paypal|zelle|transferencia|otro|desconocido",
  "monto": 0.0,
  "moneda": "VES|USD|USDT|EUR",
  "referencia": "string",
  "banco": "string",
  "telefono": "string",
  "nombre": "string",
  "fecha": "string",
  "confianza": "alta|media|baja"
}
''';

      String? text;
      dynamic lastError;

      for (final apiKey in apiKeys) {
        for (final modelName in modelsToTry) {
          try {
            final model = GenerativeModel(
              model: modelName,
              apiKey: apiKey,
              generationConfig: GenerationConfig(
                responseMimeType: 'application/json',
                temperature: 0.1,
              ),
            );
            final res = await model.generateContent([
              Content.multi([
                TextPart(promptText),
                DataPart('image/jpeg', imageBytes),
              ])
            ]).timeout(const Duration(seconds: 25));

            if (res.text != null && res.text!.isNotEmpty) {
              text = res.text;
              break;
            }
          } catch (err) {
            lastError = err;
            if (err.toString().contains('429') ||
                err.toString().contains('Quota exceeded')) {
              break;
            }
          }
        }
        if (text != null && text.isNotEmpty) break;
      }

      if (text == null && openRouterKey.isNotEmpty) {
        try {
          final base64Image = base64Encode(imageBytes);
          final openRouterRes = await http
              .post(
                Uri.parse('https://openrouter.ai/api/v1/chat/completions'),
                headers: {
                  'Authorization': 'Bearer $openRouterKey',
                  'Content-Type': 'application/json',
                },
                body: jsonEncode({
                  'model': 'google/gemini-2.0-flash-exp:free',
                  'messages': [
                    {
                      'role': 'user',
                      'content': [
                        {'type': 'text', 'text': promptText},
                        {
                          'type': 'image_url',
                          'image_url': {
                            'url': 'data:image/jpeg;base64,$base64Image'
                          }
                        }
                      ]
                    }
                  ],
                  'response_format': {'type': 'json_object'},
                }),
              )
              .timeout(const Duration(seconds: 25));

          if (openRouterRes.statusCode == 200) {
            final jsonBody = jsonDecode(openRouterRes.body);
            text = jsonBody['choices']?[0]?['message']?['content']?.toString();
          }
        } catch (orErr) {
          lastError = orErr;
        }
      }

      if (text == null) {
        throw Exception('API_ERROR: $lastError');
      }

      text = text.replaceAll('```json', '').replaceAll('```', '').trim();
      return jsonDecode(text) as Map<String, dynamic>;
    } catch (e) {
      debugPrint('GeminiVisionService: error verificando comprobante: $e');
      throw Exception('API_ERROR: $e');
    }
  }
}
