import '/components/cached_product_image.dart';
import '/flutter_flow/flutter_flow_theme.dart';
import '/backend/supabase/supabase.dart';
import '/services/cart_service.dart';
import '/services/favorites_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '/pages/full_cart_view/full_cart_view_model.dart';

class CartListComponent extends StatelessWidget {
  const CartListComponent({
    super.key,
    required this.items,
    required this.onUpdate,
  });

  final List<dynamic> items;
  final VoidCallback onUpdate;

  Future<Map<String, ProductosRow>> _loadCartProducts() async {
    final productIds = items
        .map((e) => (e.idProducto ?? '').toString().trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (productIds.isEmpty) return {};

    final rows = await SupaFlow.client
        .from('productos')
        .select('id, nombre, precio, stock, image_path, activo')
        .inFilter('id', productIds);

    final result = <String, ProductosRow>{};
    for (final raw in (rows as List<dynamic>)) {
      final row = ProductosRow(Map<String, dynamic>.from(raw as Map));
      result[row.id] = row;
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }

    return FutureBuilder<Map<String, ProductosRow>>(
      future: _loadCartProducts(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24.0),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final productsById = snapshot.data!;
        return ListView.builder(
          padding: EdgeInsets.zero,
          primary: false,
          shrinkWrap: true,
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            final product = productsById[item.idProducto];
            if (product == null) return const SizedBox.shrink();
            return _CartItem(
              item: item,
              product: product,
              onUpdate: onUpdate,
            );
          },
        );
      },
    );
  }
}

class _CartItem extends StatelessWidget {
  final dynamic item;
  final ProductosRow product;
  final VoidCallback onUpdate;

  const _CartItem({
    required this.item,
    required this.product,
    required this.onUpdate,
  });

  @override
  Widget build(BuildContext context) {
    final bool isOutOfStock = product.stock <= 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(8.0),
        decoration: BoxDecoration(
          color: isOutOfStock
              ? FlutterFlowTheme.of(context)
                  .primaryBackground
                  .withValues(alpha: 0.5)
              : FlutterFlowTheme.of(context).secondaryBackground,
          boxShadow: [
            BoxShadow(
              color: FlutterFlowTheme.of(context).alternate,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          children: [
            Checkbox(
              value: isOutOfStock
                  ? false
                  : context
                      .watch<FullCartViewModel>()
                      .selectedItemIds
                      .contains(item.idProducto),
              onChanged: isOutOfStock
                  ? null
                  : (val) {
                      context
                          .read<FullCartViewModel>()
                          .toggleSelection(item.idProducto);
                      onUpdate();
                    },
              activeColor: FlutterFlowTheme.of(context).primary,
            ),
            GestureDetector(
              onTap: isOutOfStock
                  ? null
                  : () {
                      context
                          .read<FullCartViewModel>()
                          .toggleSelection(item.idProducto);
                      onUpdate();
                    },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12.0),
                child: ColorFiltered(
                  colorFilter: isOutOfStock
                      ? const ColorFilter.mode(
                          Colors.grey, BlendMode.saturation)
                      : const ColorFilter.mode(
                          Colors.transparent, BlendMode.srcOver),
                  child: BottekiaNetworkImage(
                    imageUrl: product.imagePath?.firstOrNull,
                    width: 70.0,
                    height: 70.0,
                    fit: BoxFit.cover,
                    memCacheWidth: 200,
                  ),
                ),
              ),
            ),
            Expanded(
              child: GestureDetector(
                onTap: isOutOfStock
                    ? null
                    : () {
                        context
                            .read<FullCartViewModel>()
                            .toggleSelection(item.idProducto);
                        onUpdate();
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.nombre,
                        style: FlutterFlowTheme.of(context)
                            .titleMedium
                            .override(
                              fontFamily: 'Inter',
                              color: isOutOfStock
                                  ? FlutterFlowTheme.of(context).secondaryText
                                  : FlutterFlowTheme.of(context).primaryText,
                            ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (isOutOfStock)
                        Text(
                          'AGOTADO',
                          style:
                              FlutterFlowTheme.of(context).bodySmall.override(
                                    fontFamily: 'Inter',
                                    color: Colors.red,
                                    fontWeight: FontWeight.bold,
                                  ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Container(
              constraints: const BoxConstraints(minWidth: 112),
              alignment: Alignment.centerRight,
              child: isOutOfStock
                  ? _OutOfStockAction(
                      item: item,
                      onUpdate: onUpdate,
                    )
                  : _QuantityControls(
                      item: item,
                      product: product,
                      onUpdate: onUpdate,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OutOfStockAction extends StatelessWidget {
  final dynamic item;
  final VoidCallback onUpdate;

  const _OutOfStockAction({required this.item, required this.onUpdate});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        IconButton(
          tooltip: 'Mover a Favoritos',
          icon: Icon(Icons.favorite_outline,
              color: FlutterFlowTheme.of(context).primary, size: 20),
          onPressed: () async {
            await FavoritesService.instance.toggleFavorite(item.idProducto);
            await CartService.instance.removeItem(item.idProducto, 0.0);
            onUpdate();
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Movido a favoritos. Te avisaremos cuando haya stock',
                  style: FlutterFlowTheme.of(context)
                      .bodyMedium
                      .override(color: Colors.white),
                ),
                backgroundColor: FlutterFlowTheme.of(context).primary,
              ),
            );
          },
        ),
        IconButton(
          tooltip: 'Eliminar del carrito',
          icon: const Icon(Icons.delete_outline_rounded,
              color: Colors.redAccent, size: 20),
          onPressed: () async {
            await CartService.instance.removeItem(item.idProducto, 0.0);
            onUpdate();
          },
        ),
      ],
    );
  }
}

class _QuantityControls extends StatelessWidget {
  final dynamic item;
  final ProductosRow product;
  final VoidCallback onUpdate;

  const _QuantityControls({
    required this.item,
    required this.product,
    required this.onUpdate,
  });

  @override
  Widget build(BuildContext context) {
    final bool isOutOfStock = product.stock <= 0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: isOutOfStock
              ? null
              : () async {
                  if (item.cantidad > 1) {
                    await CartService.instance
                        .decrementItem(item.idProducto, product.precio ?? 0.0);
                    onUpdate();
                  }
                },
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
            child: Text(
              '-',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: (isOutOfStock || item.cantidad <= 1)
                    ? Colors.grey
                    : FlutterFlowTheme.of(context).primaryText,
              ),
            ),
          ),
        ),
        Text('${item.cantidad}',
            style: FlutterFlowTheme.of(context).titleMedium),
        InkWell(
          onTap: isOutOfStock || item.cantidad >= product.stock
              ? null
              : () async {
                  await CartService.instance
                      .addItem(item.idProducto, product.precio ?? 0.0);
                  onUpdate();
                },
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
            child: Text(
              '+',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: (isOutOfStock || item.cantidad >= product.stock)
                    ? Colors.grey
                    : FlutterFlowTheme.of(context).primaryText,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Eliminar producto',
          icon: const Icon(Icons.delete_outline_rounded,
              size: 20, color: Colors.redAccent),
          constraints: const BoxConstraints(),
          padding: const EdgeInsets.all(6),
          onPressed: () async {
            await CartService.instance
                .removeItem(item.idProducto, product.precio ?? 0.0);
            onUpdate();
          },
        ),
      ],
    );
  }
}
