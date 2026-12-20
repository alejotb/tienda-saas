import 'package:baul_pandora/app_state.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:flutter/foundation.dart';

class SyncResult {
  final bool success;
  final String message;
  final double durationSeconds;
  final Map<String, dynamic> summary;

  SyncResult({
    required this.success,
    required this.message,
    this.durationSeconds = 0.0,
    this.summary = const {},
  });
}

class WooCommerceSyncService {
  static final WooCommerceSyncService _instance = WooCommerceSyncService._internal();
  factory WooCommerceSyncService() => _instance;
  WooCommerceSyncService._internal();

  /// Sincroniza pedidos y movimientos de WooCommerce de la tienda activa
  Future<SyncResult> syncOrders({String? storeId}) async {
    return await syncAllProducts(target: 'orders', storeId: storeId);
  }

  /// Sincroniza WooCommerce directamente desde la Edge Function autenticada `sync-woocommerce`
  /// usando las credenciales privadas de `tienda_integraciones` de la tienda activa.
  Future<SyncResult> syncAllProducts({
    String target = 'all',
    String? storeId,
  }) async {
    final activeStoreId = (storeId ?? FFAppState().activeStoreId).trim();
    if (activeStoreId.isEmpty) {
      return SyncResult(
        success: false,
        message: 'No hay una tienda activa seleccionada para sincronizar.',
      );
    }

    final startTime = DateTime.now();
    try {
      debugPrint('🚀 Sincronizando WooCommerce para tienda $activeStoreId ($target)...');

      final functionResponse = await SupaFlow.client.functions.invoke(
        'sync-woocommerce',
        body: {
          'target': target,
          'tienda_id': activeStoreId,
        },
      );

      final duration =
          DateTime.now().difference(startTime).inMilliseconds / 1000.0;

      if (functionResponse.status == 200 && functionResponse.data is Map) {
        final data = Map<String, dynamic>.from(functionResponse.data as Map);
        if (data['success'] == false) {
          return SyncResult(
            success: false,
            message: data['error']?.toString() ?? 'Error al sincronizar con WooCommerce.',
            durationSeconds: duration,
          );
        }

        final serverDuration =
            (data['duration_seconds'] as num?)?.toDouble() ?? duration;
        final summary = Map<String, dynamic>.from(data['summary'] ?? {});
        final int catCount = (summary['categories_synced'] as num?)?.toInt() ?? 0;
        final int prodCount = (summary['products_synced'] as num?)?.toInt() ?? 0;
        final int varCount = (summary['variations_synced'] as num?)?.toInt() ?? 0;
        final int ordCount = (summary['orders_synced'] as num?)?.toInt() ?? 0;
        final int movCount = (summary['movements_created'] as num?)?.toInt() ?? 0;

        final List<String> details = [];
        if (prodCount > 0) details.add('📦 $prodCount productos');
        if (varCount > 0) details.add('🔀 $varCount variaciones');
        if (catCount > 0) details.add('📂 $catCount categorías');
        if (ordCount > 0) details.add('🛒 $ordCount pedidos');
        if (movCount > 0) details.add('📊 $movCount movimientos');

        final String detailMsg =
            '✅ ¡Sincronización completada (${serverDuration.toStringAsFixed(1)}s)!\n'
            '${details.isNotEmpty ? details.join(' | ') : 'Todo sincronizado.'}';

        return SyncResult(
          success: true,
          message: detailMsg,
          durationSeconds: serverDuration,
          summary: summary,
        );
      }

      final errMsg = functionResponse.data is Map
          ? (functionResponse.data['error']?.toString() ??
              'Error del servidor (${functionResponse.status})')
          : 'Error del servidor (${functionResponse.status})';
      return SyncResult(
        success: false,
        message: 'No se pudo completar la sincronización: $errMsg',
        durationSeconds: duration,
      );
    } catch (e) {
      debugPrint('🔥 Error invocando sync-woocommerce: $e');
      return SyncResult(
        success: false,
        message:
            'No se pudo conectar con la sincronización de WooCommerce. Verifica tus credenciales en Integraciones.',
        durationSeconds:
            DateTime.now().difference(startTime).inMilliseconds / 1000.0,
      );
    }
  }
}
