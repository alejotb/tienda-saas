import 'package:flutter/foundation.dart';
import 'package:baul_pandora/app_state.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/flutter_flow/nav/nav.dart';

class AdminService {
  static final AdminService instance = AdminService._internal();
  AdminService._internal();

  String _resolveStoreId(String? storeId) {
    final candidate = (storeId ?? FFAppState().activeStoreId).trim();
    return candidate;
  }

  /// Cambia el estado de un pedido a 'confirmado'.
  /// Se usa tanto para pedidos normales como para apartados.
  Future<bool> confirmOrder(String pedidoId, {String? storeId}) async {
    final activeStoreId = _resolveStoreId(storeId);
    if (activeStoreId.isEmpty) return false;
    if (!AppStateNotifier.instance.hasPermission('confirmar_pagos')) return false;

    try {
      await SupaFlow.client
          .from('pedidos')
          .update({'status': 'confirmado'})
          .eq('id', pedidoId)
          .eq('tienda_id', activeStoreId);
      return true;
    } catch (e) {
      debugPrint('Error confirming order $pedidoId: $e');
      return false;
    }
  }

  /// Cambia el estado de un pedido a 'rechazado'.
  Future<bool> rejectOrder(String pedidoId, {String? reason, String? storeId}) async {
    final activeStoreId = _resolveStoreId(storeId);
    if (activeStoreId.isEmpty) return false;
    if (!AppStateNotifier.instance.hasPermission('confirmar_pagos')) return false;

    try {
      final order = await SupaFlow.client
          .from('pedidos')
          .select('datos_pago')
          .eq('id', pedidoId)
          .eq('tienda_id', activeStoreId)
          .maybeSingle();
      if (order == null) return false;

      final datosPago = order['datos_pago'] is Map
          ? Map<String, dynamic>.from(order['datos_pago'] as Map)
          : <String, dynamic>{};

      if (reason != null && reason.trim().isNotEmpty) {
        datosPago['motivo_rechazo'] = reason.trim();
      }

      await SupaFlow.client
          .from('pedidos')
          .update({
            'status': 'rechazado',
            'datos_pago': datosPago,
          })
          .eq('id', pedidoId)
          .eq('tienda_id', activeStoreId);
      return true;
    } catch (e) {
      debugPrint('Error rejecting order $pedidoId: $e');
      return false;
    }
  }

  /// Cambia el estado de un pedido a 'completado' (entregado).
  Future<bool> markAsDelivered(String pedidoId, {String? storeId}) async {
    final activeStoreId = _resolveStoreId(storeId);
    if (activeStoreId.isEmpty) return false;
    if (!AppStateNotifier.instance.hasPermission('gestionar_despachos')) {
      return false;
    }

    try {
      await SupaFlow.client
          .from('pedidos')
          .update({'status': 'completado'})
          .eq('id', pedidoId)
          .eq('tienda_id', activeStoreId);
      return true;
    } catch (e) {
      debugPrint('Error marking order as delivered $pedidoId: $e');
      return false;
    }
  }

  /// Recupera pedidos filtrados por un status específico o una lista de ellos,
  /// acotados a la tienda activa (fail-closed) e integrando datos de 'pagos'.
  Future<List<PedidosRow>> getOrdersByStatus(
    dynamic status, {
    String? storeId,
  }) async {
    final activeStoreId = _resolveStoreId(storeId);
    if (activeStoreId.isEmpty) return [];

    try {
      final rows = await PedidosTable().queryRows(
        queryFn: (q) {
          var query = q.eq('tienda_id', activeStoreId);
          if (status is List<String>) {
            query = query.inFilter('status', status);
          } else {
            query = query.eq('status', status as String);
          }
          return query.order('created_at', ascending: false);
        },
      );

      if (rows.isNotEmpty) {
        try {
          final pedidoIds = rows.map((r) => r.id).toList();
          final pagosList = await SupaFlow.client
              .from('pagos')
              .select()
              .eq('tienda_id', activeStoreId)
              .inFilter('pedido_id', pedidoIds);

          final Map<String, Map<String, dynamic>> pagosByPedido = {};
          for (var p in (pagosList as List)) {
            if (p is Map && p['pedido_id'] != null) {
              pagosByPedido[p['pedido_id'].toString()] =
                  Map<String, dynamic>.from(p);
            }
          }

          for (var row in rows) {
            final pago = pagosByPedido[row.id];
            if (pago != null) {
              final currentDatos = row.datosPago is Map
                  ? Map<String, dynamic>.from(row.datosPago as Map)
                  : <String, dynamic>{};

              if (pago['comprobante_url'] != null &&
                  currentDatos['comprobante_url'] == null) {
                currentDatos['comprobante_url'] = pago['comprobante_url'];
              }
              if (pago['ai_data'] != null && currentDatos['ai_data'] == null) {
                currentDatos['ai_data'] = pago['ai_data'];
              }
              if (pago['referencia'] != null &&
                  (currentDatos['referencia'] == null ||
                      currentDatos['referencia'] == '')) {
                currentDatos['referencia'] = pago['referencia'];
              }
              if (pago['amount_ves'] != null &&
                  currentDatos['montoVes'] == null) {
                currentDatos['montoVes'] = pago['amount_ves'];
              }
              if (pago['exchange_rate_applied'] != null &&
                  currentDatos['tasaAplicada'] == null) {
                currentDatos['tasaAplicada'] = pago['exchange_rate_applied'];
              }
              if (pago['banco_emisor'] != null &&
                  currentDatos['bancoEnviado'] == null) {
                currentDatos['bancoEnviado'] = pago['banco_emisor'];
              }
              if (pago['telefono_emisor'] != null &&
                  currentDatos['numeroTelefono'] == null) {
                currentDatos['numeroTelefono'] = pago['telefono_emisor'];
              }

              row.datosPago = currentDatos;
            }
          }
        } catch (pagoError) {
          debugPrint('Nota: No se pudo adjuntar datos adicionales de pagos: $pagoError');
        }
      }

      return rows;
    } catch (e) {
      debugPrint('Error fetching orders by status $status: $e');
      return [];
    }
  }

  /// Método helper para obtener los status críticos del dashboard
  static const List<String> statusNormalConfirm = ['pendiente', 'pagado', 'pendiente_pago'];
  static const List<String> statusApartadoConfirm = ['pendiente_apartados', 'apartado'];
  static const String statusConfirmed = 'confirmado';
  static const String statusCompleted = 'completado';
}
