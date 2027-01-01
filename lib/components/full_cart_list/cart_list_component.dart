import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/components/cached_product_image.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/pages/full_cart_view/full_cart_view_model.dart';
import 'package:baul_pandora/pages/main_home_page/main_home_page_widget.dart';
import 'package:baul_pandora/services/cart_service.dart';
import 'package:baul_pandora/services/exchange_rate_service.dart';
import 'package:baul_pandora/services/favorites_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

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
    final theme = FlutterFlowTheme.of(context);
    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        decoration: BoxDecoration(
          color: theme.secondaryBackground,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: theme.alternate),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: theme.storeContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.shopping_bag_outlined,
                  size: 28, color: theme.primary),
            ),
            const SizedBox(height: 14),
            Text(
              'Tu carrito está vacío',
              style: GoogleFonts.interTight(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: theme.primaryText,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Explora el catálogo y agrega los productos que quieras comprar o apartar.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13.5,
                color: theme.secondaryText,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () => context.goNamed(MainHomePageWidget.routeName),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.primary,
                foregroundColor: theme.onPrimary,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Explorar catálogo'),
            ),
          ],
        ),
      );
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
        final availableItems = <dynamic>[];
        final oosItems = <dynamic>[];
        for (final item in items) {
          final p = productsById[item.idProducto];
          if (p == null) continue;
          if ((p.stock ?? 0) <= 0) {
            oosItems.add(item);
          } else {
            availableItems.add(item);
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final item in availableItems)
              _CartItem(
                item: item,
                product: productsById[item.idProducto]!,
                onUpdate: onUpdate,
              ),
            if (oosItems.isNotEmpty) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 16, color: theme.secondaryText),
                    const SizedBox(width: 6),
                    Text(
                      'No disponibles por ahora (${oosItems.length})',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: theme.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              for (final item in oosItems)
                _CartItem(
                  item: item,
                  product: productsById[item.idProducto]!,
                  onUpdate: onUpdate,
                ),
            ],
          ],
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
    final theme = FlutterFlowTheme.of(context);
    final cartModel = context.watch<FullCartViewModel>();
    final store = StoreThemeService.instance.currentStore;
    final int stock = product.stock ?? 0;
    final bool isOutOfStock = stock <= 0;
    final bool isLowStock = stock > 0 && stock <= 5;
    final int qty = (item.cantidad as num?)?.toInt() ?? 1;
    final double unitPrice = product.precio ?? 0.0;
    final double lineTotal = unitPrice * qty;
    final double rate = ExchangeRateService.resolveEffectiveRateSync(
      store: store,
      bcvRate: cartModel.bcvRateGetter,
    );
    final bool showVes = (store?.mostrarDobleMoneda ?? true) && rate > 0;
    final bool isSelected = !isOutOfStock &&
        cartModel.selectedItemIds.contains(item.idProducto);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12.0),
        decoration: BoxDecoration(
          color: theme.secondaryBackground,
          borderRadius: BorderRadius.circular(14.0),
          border: Border.all(
            color: isSelected
                ? theme.primary.withValues(alpha: 0.45)
                : theme.alternate,
            width: isSelected ? 1.4 : 1.0,
          ),
        ),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isOutOfStock)
                  Checkbox(
                    value: isSelected,
                    onChanged: (_) {
                      context
                          .read<FullCartViewModel>()
                          .toggleSelection(item.idProducto);
                      onUpdate();
                    },
                    activeColor: theme.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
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
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            product.nombre ?? 'Producto',
                            style: GoogleFonts.inter(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: isOutOfStock
                                  ? theme.secondaryText
                                  : theme.primaryText,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (isOutOfStock)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: theme.errorContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Agotado',
                                style: GoogleFonts.inter(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: theme.onErrorContainer,
                                ),
                              ),
                            )
                          else if (isLowStock)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: theme.warningContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '¡Últimas $stock!',
                                style: GoogleFonts.inter(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: theme.onWarningContainer,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Precio unitario: ${ExchangeRateService.formatUsd(unitPrice)}${showVes ? ' (${ExchangeRateService.formatVes(unitPrice, rate)})' : ''}',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: theme.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Eliminar del carrito',
                  icon: Icon(Icons.delete_outline_rounded,
                      color: theme.secondaryText, size: 20),
                  onPressed: () async {
                    await CartService.instance.removeItem(item.idProducto, 0.0);
                    if (context.mounted) {
                      context
                          .read<FullCartViewModel>()
                          .selectedItemIds
                          .remove(item.idProducto);
                      context.read<FullCartViewModel>().updateSelectedTotal();
                    }
                    onUpdate();
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            Divider(height: 1, color: theme.alternate),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (isOutOfStock)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await FavoritesService.instance
                          .toggleFavorite(item.idProducto);
                      await CartService.instance
                          .removeItem(item.idProducto, 0.0);
                      onUpdate();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text(
                            'Movido a favoritos. Te avisaremos cuando vuelva el stock.',
                          ),
                          backgroundColor: theme.primary,
                        ),
                      );
                    },
                    icon: const Icon(Icons.favorite_border_rounded, size: 15),
                    label: const Text('Mover a favoritos',
                        style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.primaryText,
                      side: BorderSide(color: theme.alternate),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  )
                else
                  Container(
                    height: 36,
                    decoration: BoxDecoration(
                      color: theme.primaryBackground,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: theme.alternate),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: qty > 1
                              ? () async {
                                  await CartService.instance.decrementItem(
                                    item.idProducto,
                                    unitPrice,
                                  );
                                  onUpdate();
                                }
                              : null,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            child: Icon(
                              Icons.remove_rounded,
                              size: 16,
                              color: qty > 1
                                  ? theme.primaryText
                                  : theme.secondaryText,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            '$qty',
                            style: GoogleFonts.interTight(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: theme.primaryText,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: qty < stock
                              ? () async {
                                  await CartService.instance.addItem(
                                    item.idProducto,
                                    unitPrice,
                                  );
                                  onUpdate();
                                }
                              : null,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            child: Icon(
                              Icons.add_rounded,
                              size: 16,
                              color: qty < stock
                                  ? theme.primaryText
                                  : theme.secondaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      ExchangeRateService.formatUsd(lineTotal),
                      style: GoogleFonts.interTight(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: isOutOfStock
                            ? theme.secondaryText
                            : theme.primaryText,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (showVes)
                      Text(
                        ExchangeRateService.formatVes(lineTotal, rate),
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          color: theme.secondaryText,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
