import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:baul_pandora/app_state.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/components/cached_product_image.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/pages/product_details/product_details_widget.dart';
import 'package:baul_pandora/pages/storefront/storefront_resolver_page.dart';
import 'package:baul_pandora/services/cart_service.dart';
import 'package:baul_pandora/services/discount_service.dart';
import 'package:baul_pandora/services/exchange_rate_service.dart';
import 'package:baul_pandora/services/favorites_service.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

enum BottekiaCardMode {
  classicGrid,
  boutiqueGrid,
  expressList,
  compactHorizontal,
}

/// Tarjeta unificada de producto estilo Stitch para toda la tienda pública
/// (Catálogo Clásico, Boutique Visual, Lista Express, Novedades, Favoritos y Búsqueda).
class BottekiaProductCard extends StatelessWidget {
  const BottekiaProductCard({
    super.key,
    required this.product,
    this.mode = BottekiaCardMode.classicGrid,
    this.activeDiscounts = const [],
    this.effectiveRate = 0.0,
    this.categoryLabel,
    this.onTapOverride,
  });

  final ProductosRow product;
  final BottekiaCardMode mode;
  final List<DiscountRule> activeDiscounts;
  final double effectiveRate;
  final String? categoryLabel;
  final VoidCallback? onTapOverride;

  void _openProductDetails(BuildContext context) {
    if (onTapOverride != null) {
      onTapOverride!();
      return;
    }
    final slug = FFAppState().activeStoreSlug;
    if (slug.isNotEmpty) {
      context.pushNamed(
        StorefrontResolverPage.productRouteName,
        pathParameters: {
          'slug': slug,
          'productId': product.id,
        },
      );
    } else {
      context.pushNamed(
        ProductDetailsWidget.routeName,
        queryParameters: {
          'productRef': serializeParam(product, ParamType.SupabaseRow),
        }.withoutNulls,
      );
    }
  }

  Future<void> _toggleFavorite(BuildContext context, bool currentlyFav) async {
    await FavoritesService.instance.toggleFavorite(product.id);
    if (!context.mounted) return;
    final name = product.nombre ?? 'Producto';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            currentlyFav
                ? 'Quitaste "$name" de tus favoritos.'
                : 'Guardaste "$name" en tus favoritos.',
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _addToCart(BuildContext context, double unitPrice) async {
    final stock = product.stock ?? 0;
    if (stock <= 0) {
      await _toggleFavorite(
        context,
        FFAppState().itemsFavoritos.contains(product.id),
      );
      return;
    }
    if (product.esVariable == true) {
      _openProductDetails(context);
      return;
    }
    await CartService.instance.addItem(product.id, unitPrice);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Agregaste "${product.nombre ?? 'Producto'}" al carrito.'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<FFAppState>();
    final theme = FlutterFlowTheme.of(context);
    final StoreData? store = StoreThemeService.instance.currentStore;
    final userRow = AppStateNotifier.instance.currentUserRow;

    final int stock = product.stock ?? 0;
    final bool outOfStock = stock <= 0;
    final bool lowStock = stock > 0 && stock <= 5;
    final bool isVariable = product.esVariable == true;
    final double basePrice = product.precio ?? 0.0;

    final promo = DiscountService.evaluateProductPrice(
      originalPrice: basePrice,
      productId: product.id,
      productCategoryIds: product.categorias,
      rules: activeDiscounts,
      userId: userRow?.id,
      userLoyaltyPoints: userRow?.puntosLealtad ?? 0,
    );

    final double displayPrice = promo.hasDiscount && !promo.isBundlePromo
        ? promo.finalPrice
        : basePrice;

    final bool showDualCurrency =
        (store?.mostrarDobleMoneda ?? true) && effectiveRate > 0;
    final String vesText = showDualCurrency
        ? ExchangeRateService.formatVes(displayPrice, effectiveRate)
        : '';

    final bool isFav = appState.itemsFavoritos.contains(product.id);
    final cartMatches =
        appState.itemsCarrito.where((c) => c.idProducto == product.id);
    final int cartQty = cartMatches.isNotEmpty ? cartMatches.first.cantidad : 0;
    final bool inCart = cartQty > 0;

    final images = product.imagePath ?? const <String>[];
    final String? coverImage = images.isNotEmpty ? images.first : null;

    if (mode == BottekiaCardMode.compactHorizontal) {
      return _buildCompactHorizontal(
        context: context,
        theme: theme,
        coverImage: coverImage,
        promo: promo,
        displayPrice: displayPrice,
        basePrice: basePrice,
        vesText: vesText,
        outOfStock: outOfStock,
        lowStock: lowStock,
        stock: stock,
      );
    }

    if (mode == BottekiaCardMode.expressList) {
      return _buildExpressListCard(
        context: context,
        theme: theme,
        coverImage: coverImage,
        promo: promo,
        displayPrice: displayPrice,
        basePrice: basePrice,
        vesText: vesText,
        outOfStock: outOfStock,
        lowStock: lowStock,
        stock: stock,
        isVariable: isVariable,
        isFav: isFav,
        cartQty: cartQty,
        inCart: inCart,
      );
    }

    return _buildGridCard(
      context: context,
      theme: theme,
      coverImage: coverImage,
      promo: promo,
      displayPrice: displayPrice,
      basePrice: basePrice,
      vesText: vesText,
      outOfStock: outOfStock,
      lowStock: lowStock,
      stock: stock,
      isVariable: isVariable,
      isFav: isFav,
      cartQty: cartQty,
      inCart: inCart,
    );
  }

  Widget _buildGridCard({
    required BuildContext context,
    required FlutterFlowTheme theme,
    required String? coverImage,
    required ProductDiscountResult promo,
    required double displayPrice,
    required double basePrice,
    required String vesText,
    required bool outOfStock,
    required bool lowStock,
    required int stock,
    required bool isVariable,
    required bool isFav,
    required int cartQty,
    required bool inCart,
  }) {
    final isCompactWidth = MediaQuery.sizeOf(context).width < 520;
    return Material(
      color: theme.secondaryBackground,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () => _openProductDetails(context),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: inCart ? theme.primary : theme.alternate,
              width: inCart ? 1.5 : 1.0,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Imagen + badges
              Expanded(
                flex: mode == BottekiaCardMode.boutiqueGrid ? 6 : 5,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(
                      color: theme.primaryBackground,
                      child: Opacity(
                        opacity: outOfStock ? 0.55 : 1.0,
                        child: BottekiaNetworkImage(
                          imageUrl: coverImage,
                          fit: BoxFit.cover,
                          memCacheWidth:
                              mode == BottekiaCardMode.boutiqueGrid ? 700 : 500,
                        ),
                      ),
                    ),
                    // Badges superiores izquierdos (Stock + Promoción)
                    Positioned(
                      top: 8,
                      left: 8,
                      right: 44,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _buildStockPill(theme, outOfStock, lowStock, stock),
                          if (promo.hasDiscount)
                            _buildPromoPill(theme, promo.badgeLabel),
                        ],
                      ),
                    ),
                    // Favorito superior derecho
                    Positioned(
                      top: 8,
                      right: 8,
                      child: InkWell(
                        onTap: () => _toggleFavorite(context, isFav),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: theme.secondaryBackground
                                .withValues(alpha: 0.92),
                            shape: BoxShape.circle,
                            border: Border.all(color: theme.alternate),
                          ),
                          child: Icon(
                            isFav
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: 17,
                            color: isFav ? theme.error : theme.primaryText,
                          ),
                        ),
                      ),
                    ),
                    if ((product.imagePath?.length ?? 0) > 1)
                      Positioned(
                        bottom: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.collections_rounded,
                                  size: 12, color: Colors.white),
                              const SizedBox(width: 3),
                              Text(
                                '${product.imagePath?.length ?? 0}',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Cuerpo de texto, precios y acción
              Padding(
                padding: EdgeInsets.all(isCompactWidth ? 10 : 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (categoryLabel != null && categoryLabel!.isNotEmpty) ...[
                      Text(
                        isVariable ? '$categoryLabel • Variantes' : categoryLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: theme.secondaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      product.nombre ?? 'Producto',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: isCompactWidth ? 13 : 14,
                        fontWeight: FontWeight.w600,
                        color: theme.primaryText,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          ExchangeRateService.formatUsd(displayPrice),
                          style: GoogleFonts.interTight(
                            fontSize: isCompactWidth ? 16 : 18,
                            fontWeight: FontWeight.w700,
                            color: theme.primaryText,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (promo.hasDiscount && !promo.isBundlePromo)
                          Text(
                            ExchangeRateService.formatUsd(basePrice),
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: theme.secondaryText,
                              decoration: TextDecoration.lineThrough,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                      ],
                    ),
                    if (vesText.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '$vesText • Tasa BCV',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: theme.secondaryText,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    _buildBottomAction(
                      context: context,
                      theme: theme,
                      outOfStock: outOfStock,
                      isVariable: isVariable,
                      inCart: inCart,
                      cartQty: cartQty,
                      stock: stock,
                      unitPrice: displayPrice,
                      isFav: isFav,
                      compact: isCompactWidth,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExpressListCard({
    required BuildContext context,
    required FlutterFlowTheme theme,
    required String? coverImage,
    required ProductDiscountResult promo,
    required double displayPrice,
    required double basePrice,
    required String vesText,
    required bool outOfStock,
    required bool lowStock,
    required int stock,
    required bool isVariable,
    required bool isFav,
    required int cartQty,
    required bool inCart,
  }) {
    return Material(
      color: theme.secondaryBackground,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => _openProductDetails(context),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: inCart ? theme.primary : theme.alternate,
              width: inCart ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 84,
                  height: 84,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Opacity(
                        opacity: outOfStock ? 0.55 : 1.0,
                        child: BottekiaNetworkImage(
                          imageUrl: coverImage,
                          fit: BoxFit.cover,
                          memCacheWidth: 240,
                        ),
                      ),
                      if (promo.hasDiscount)
                        Positioned(
                          top: 4,
                          left: 4,
                          child: _buildPromoPill(theme, promo.badgeLabel),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        _buildStockPill(theme, outOfStock, lowStock, stock),
                        const Spacer(),
                        InkWell(
                          onTap: () => _toggleFavorite(context, isFav),
                          borderRadius: BorderRadius.circular(999),
                          child: Padding(
                            padding: const EdgeInsets.all(4.0),
                            child: Icon(
                              isFav
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 18,
                              color: isFav ? theme.error : theme.secondaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      product.nombre ?? 'Producto',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: theme.primaryText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    ExchangeRateService.formatUsd(displayPrice),
                                    style: GoogleFonts.interTight(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: theme.primaryText,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                  if (promo.hasDiscount && !promo.isBundlePromo)
                                    Text(
                                      ExchangeRateService.formatUsd(basePrice),
                                      style: GoogleFonts.inter(
                                        fontSize: 11,
                                        color: theme.secondaryText,
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                ],
                              ),
                              if (vesText.isNotEmpty)
                                Text(
                                  vesText,
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    color: theme.secondaryText,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 132,
                          child: _buildBottomAction(
                            context: context,
                            theme: theme,
                            outOfStock: outOfStock,
                            isVariable: isVariable,
                            inCart: inCart,
                            cartQty: cartQty,
                            stock: stock,
                            unitPrice: displayPrice,
                            isFav: isFav,
                            compact: true,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactHorizontal({
    required BuildContext context,
    required FlutterFlowTheme theme,
    required String? coverImage,
    required ProductDiscountResult promo,
    required double displayPrice,
    required double basePrice,
    required String vesText,
    required bool outOfStock,
    required bool lowStock,
    required int stock,
  }) {
    return Material(
      color: theme.secondaryBackground,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => _openProductDetails(context),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 240,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.alternate),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 68,
                  height: 68,
                  child: BottekiaNetworkImage(
                    imageUrl: coverImage,
                    fit: BoxFit.cover,
                    memCacheWidth: 200,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      promo.hasDiscount
                          ? promo.badgeLabel
                          : (outOfStock
                              ? 'Agotado'
                              : (lowStock ? 'Últimas $stock' : 'Nuevo')),
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: promo.hasDiscount
                            ? theme.error
                            : (outOfStock
                                ? theme.error
                                : (lowStock ? theme.warning : theme.primary)),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      product.nombre ?? 'Producto',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: theme.primaryText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ExchangeRateService.formatUsd(displayPrice),
                      style: GoogleFonts.interTight(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: theme.primaryText,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (vesText.isNotEmpty)
                      Text(
                        vesText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: theme.secondaryText,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStockPill(
    FlutterFlowTheme theme,
    bool outOfStock,
    bool lowStock,
    int stock,
  ) {
    final Color bg;
    final Color fg;
    final String label;
    if (outOfStock) {
      bg = theme.errorContainer;
      fg = theme.onErrorContainer;
      label = 'Agotado';
    } else if (lowStock) {
      bg = theme.warningContainer;
      fg = theme.onWarningContainer;
      label = '¡Últimas $stock!';
    } else {
      bg = theme.successContainer;
      fg = theme.onSuccessContainer;
      label = 'Disponible';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  Widget _buildPromoPill(FlutterFlowTheme theme, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: theme.error,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildBottomAction({
    required BuildContext context,
    required FlutterFlowTheme theme,
    required bool outOfStock,
    required bool isVariable,
    required bool inCart,
    required int cartQty,
    required int stock,
    required double unitPrice,
    required bool isFav,
    required bool compact,
  }) {
    if (outOfStock) {
      return SizedBox(
        width: double.infinity,
        height: 36,
        child: OutlinedButton.icon(
          onPressed: () => _toggleFavorite(context, isFav),
          icon: Icon(
            isFav
                ? Icons.notifications_active_rounded
                : Icons.notifications_none_rounded,
            size: 15,
          ),
          label: Text(
            compact ? (isFav ? 'Guardado' : 'Avisarme') : 'Avisarme al volver',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: theme.primaryText,
            side: BorderSide(color: theme.alternate),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
        ),
      );
    }

    if (isVariable) {
      return SizedBox(
        width: double.infinity,
        height: 36,
        child: ElevatedButton.icon(
          onPressed: () => _openProductDetails(context),
          icon: const Icon(Icons.tune_rounded, size: 15),
          label: Text(
            compact ? 'Elegir opción' : 'Elegir talla / opción',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: theme.primary,
            foregroundColor: theme.onPrimary,
            elevation: 0,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
        ),
      );
    }

    if (inCart) {
      return Container(
        height: 36,
        decoration: BoxDecoration(
          color: theme.storeContainer,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: theme.primary.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            InkWell(
              onTap: () => CartService.instance.decrementItem(
                product.id,
                unitPrice,
              ),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Icon(Icons.remove_rounded, size: 16, color: theme.primary),
              ),
            ),
            Flexible(
              child: Text(
                compact ? '$cartQty' : '$cartQty en carrito',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: theme.primary,
                ),
              ),
            ),
            InkWell(
              onTap: cartQty < stock
                  ? () => CartService.instance.addItem(product.id, unitPrice)
                  : null,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Icon(
                  Icons.add_rounded,
                  size: 16,
                  color: cartQty < stock ? theme.primary : theme.secondaryText,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      height: 36,
      child: ElevatedButton.icon(
        onPressed: () => _addToCart(context, unitPrice),
        icon: const Icon(Icons.add_shopping_cart_rounded, size: 15),
        label: Text(
          compact ? 'Agregar' : 'Agregar al carrito',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: theme.primary,
          foregroundColor: theme.onPrimary,
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
      ),
    );
  }
}
