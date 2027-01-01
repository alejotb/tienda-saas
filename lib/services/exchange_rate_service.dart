import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:baul_pandora/services/store_service.dart';

class ExchangeRateService {
  static final ExchangeRateService instance = ExchangeRateService._internal();
  ExchangeRateService._internal();

  static const String _apiUrl = 'https://ve.dolarapi.com/v1/dolares/oficial';
  static const double _fallbackRate = 36.5;

  double? _cachedRate;
  DateTime? _lastFetch;
  Future<double>? _inFlight;

  /// Notificador reactivo con la última tasa BCV consultada para evitar llamadas duplicadas.
  final ValueNotifier<double> bcvRateNotifier = ValueNotifier<double>(0.0);

  double get cachedBcvRate => _cachedRate ?? bcvRateNotifier.value;

  /// Obtiene la tasa del dólar oficial BCV (caché de 1 hora).
  Future<double> getBcvRate({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedRate != null && _lastFetch != null) {
      if (DateTime.now().difference(_lastFetch!) < const Duration(hours: 1)) {
        return _cachedRate!;
      }
    }

    if (!forceRefresh && _inFlight != null) {
      return _inFlight!;
    }

    final future = _fetchFromApi();
    _inFlight = future;
    try {
      return await future;
    } finally {
      _inFlight = null;
    }
  }

  Future<double> _fetchFromApi() async {
    try {
      final response = await http.get(Uri.parse(_apiUrl));
      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        if (data['promedio'] != null) {
          final rate = (data['promedio'] as num).toDouble();
          if (rate > 0) {
            _cachedRate = rate;
            _lastFetch = DateTime.now();
            bcvRateNotifier.value = rate;
            return rate;
          }
        }
      }
      throw Exception('No se pudo obtener la tasa oficial del BCV');
    } catch (e) {
      debugPrint('Error fetching BCV rate: $e');
      final fallback = _cachedRate ?? _fallbackRate;
      if (bcvRateNotifier.value <= 0) {
        bcvRateNotifier.value = fallback;
      }
      return fallback;
    }
  }

  /// Devuelve la tasa efectiva para una tienda:
  /// - Por defecto usa SIEMPRE la tasa oficial BCV automática.
  /// - Si el comerciante eligió explícitamente `tasa_modo == 'manual'` con valor > 0, usa esa tasa.
  Future<double> getEffectiveRateForStore(StoreData? store) async {
    if (store != null && store.tasaModo == 'manual' && store.tasaManual > 0) {
      return store.tasaManual;
    }
    return getBcvRate();
  }

  /// Resolución síncrona para renderizado en UI (usa caché BCV o tasa manual configurada).
  static double resolveEffectiveRateSync({
    required StoreData? store,
    required double bcvRate,
  }) {
    if (store != null && store.tasaModo == 'manual' && store.tasaManual > 0) {
      return store.tasaManual;
    }
    return bcvRate > 0 ? bcvRate : 0.0;
  }

  /// Formatea un monto en USD con formato uniforme `$48.00`.
  static String formatUsd(double amount) {
    final safe = amount.isFinite ? amount : 0.0;
    return '\$${NumberFormat('#,##0.00', 'en_US').format(safe)}';
  }

  /// Formatea un monto convertido a Bolívares con formato venezolano `Bs. 1.752,00`.
  static String formatVes(double amountUsd, double rate) {
    if (!amountUsd.isFinite || !rate.isFinite || rate <= 0) return '';
    final ves = amountUsd * rate;
    return 'Bs. ${NumberFormat('#,##0.00', 'es_VE').format(ves)}';
  }

  /// Formatea una tasa (ej. `36,50`).
  static String formatRate(double rate) {
    if (!rate.isFinite || rate <= 0) return '--';
    return NumberFormat('#,##0.00', 'es_VE').format(rate);
  }
}
