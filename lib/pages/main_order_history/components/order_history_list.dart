import 'package:flutter/material.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/auth/supabase_auth/auth_util.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/components/empty_orders/empty_orders_widget.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/pages/login_page/login_page_widget.dart';
import 'package:baul_pandora/pages/order_history_details/order_history_details_widget.dart';
import 'order_history_card.dart';
import '../main_order_history_model.dart';

class _OrderWithCount {
  const _OrderWithCount({required this.order, required this.itemCount});
  final PedidosRow order;
  final int itemCount;
}

class OrderHistoryList extends StatelessWidget {
  const OrderHistoryList({
    super.key,
    required this.model,
  });

  final MainOrderHistoryModel model;

  Future<List<_OrderWithCount>> _fetchOrdersWithCounts() async {
    final res = await SupaFlow.client
        .from('pedidos')
        .select('*, pedido_items(count)')
        .eq('cliente_id', currentUserUid)
        .neq('status', 'carrito')
        .order('created_at', ascending: false)
        .limit(100);

    return (res as List<dynamic>).map((raw) {
      final map = Map<String, dynamic>.from(raw as Map);
      int count = 0;
      final itemsMeta = map['pedido_items'];
      if (itemsMeta is List && itemsMeta.isNotEmpty && itemsMeta.first is Map) {
        count = (itemsMeta.first['count'] as num?)?.toInt() ?? 0;
      }
      map.remove('pedido_items');
      return _OrderWithCount(order: PedidosRow(map), itemCount: count);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (!loggedIn) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.account_circle_outlined,
                  size: 64, color: FlutterFlowTheme.of(context).secondaryText),
              const SizedBox(height: 16),
              Text(
                'Crea una cuenta para ver todos los pedidos que has realizado',
                textAlign: TextAlign.center,
                style: FlutterFlowTheme.of(context).bodyMedium,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () {
                  context.pushNamed(LoginPageWidget.routeName);
                },
                child: const Text('Iniciar Sesión / Registrarse'),
              ),
            ],
          ),
        ),
      );
    }

    return FutureBuilder<List<_OrderWithCount>>(
      future: _fetchOrdersWithCounts(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'No pudimos cargar tu historial de pedidos. Intenta nuevamente.',
                textAlign: TextAlign.center,
                style: FlutterFlowTheme.of(context).bodyMedium,
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return Center(
            child: SizedBox(
              width: 50.0,
              height: 50.0,
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(
                    FlutterFlowTheme.of(context).primary),
              ),
            ),
          );
        }

        final orders = snapshot.data!;

        final filteredOrders = orders.where((entry) {
          if (model.filtro.isEmpty) return true;
          return model.filtro.contains(entry.order.status);
        }).toList();

        if (filteredOrders.isEmpty) {
          return const Center(
            child: SizedBox(
              width: 300.0,
              height: 350.0,
              child: EmptyOrdersWidget(),
            ),
          );
        }

        return ListView.builder(
          padding: EdgeInsets.zero,
          primary: false,
          shrinkWrap: true,
          scrollDirection: Axis.vertical,
          itemCount: filteredOrders.length,
          itemBuilder: (context, index) {
            final entry = filteredOrders[index];
            return OrderHistoryCard(
              order: entry.order,
              itemCount: entry.itemCount,
              onTap: () {
                context.pushNamed(
                  OrderHistoryDetailsWidget.routeName,
                  queryParameters: {
                    'orderRef':
                        serializeParam(entry.order, ParamType.SupabaseRow),
                  }.withoutNulls,
                );
              },
            );
          },
        );
      },
    );
  }
}
