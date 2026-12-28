import 'package:flutter/material.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/components/cached_product_image.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:auto_size_text/auto_size_text.dart';

class OrderItemsList extends StatelessWidget {
  final String orderId;

  const OrderItemsList({super.key, required this.orderId});

  Future<List<Map<String, dynamic>>> _loadOrderItemsWithProducts() async {
    final res = await SupaFlow.client
        .from('pedido_items')
        .select(
            'id, product_id, quantity, price_at_purchase, productos(id, nombre, precio, image_path)')
        .eq('pedido_id', orderId);
    return (res as List<dynamic>)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _loadOrderItemsWithProducts(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Center(
            child: SizedBox(
              width: 50.0,
              height: 50.0,
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(
                  FlutterFlowTheme.of(context).primary,
                ),
              ),
            ),
          );
        }
        final items = snapshot.data!;
        if (items.isEmpty) {
          return const Center(child: Text('No hay productos en este pedido.'));
        }

        return ListView.builder(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          scrollDirection: Axis.vertical,
          itemCount: items.length,
          itemBuilder: (context, index) {
            return _OrderItem(itemData: items[index]);
          },
        );
      },
    );
  }
}

class _OrderItem extends StatelessWidget {
  final Map<String, dynamic> itemData;

  const _OrderItem({required this.itemData});

  @override
  Widget build(BuildContext context) {
    final prodMap = itemData['productos'] is Map
        ? Map<String, dynamic>.from(itemData['productos'] as Map)
        : null;
    final producto = prodMap != null ? ProductosRow(prodMap) : null;
    final quantity = (itemData['quantity'] as num?)?.toInt() ?? 1;
    final priceAtPurchase = (itemData['price_at_purchase'] as num?)?.toDouble();
    final precioAUsar = priceAtPurchase ?? producto?.precio ?? 0.0;

    return Container(
      width: MediaQuery.sizeOf(context).width,
      decoration: BoxDecoration(
        color: FlutterFlowTheme.of(context).secondaryBackground,
        borderRadius: BorderRadius.circular(12.0),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(0.0, 4.0, 0.0, 8.0),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12.0),
              child: BottekiaNetworkImage(
                imageUrl: producto?.imagePath?.firstOrNull,
                width: 70.0,
                height: 70.0,
                fit: BoxFit.cover,
                memCacheWidth: 200,
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 8.0, right: 4.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            valueOrDefault<String>(
                                producto?.nombre, 'Producto'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: FlutterFlowTheme.of(context).bodyLarge,
                          ),
                        ),
                        const SizedBox(width: 8.0),
                        Text(
                          formatNumber(
                            precioAUsar,
                            formatType: FormatType.decimal,
                            decimalType: DecimalType.automatic,
                            currency: '\$',
                          ),
                          style: FlutterFlowTheme.of(context).titleLarge,
                        ),
                      ],
                    ),
                    AutoSizeText(
                      'Cantidad: $quantity',
                      style: FlutterFlowTheme.of(context).labelSmall,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
