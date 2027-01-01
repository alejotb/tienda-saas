import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/components/cached_product_image.dart';
import 'package:baul_pandora/components/product_card/bottekia_product_card.dart';
import 'package:baul_pandora/components/top_nav/top_nav_widget.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/index.dart';
import 'package:baul_pandora/services/cart_service.dart';
import 'package:baul_pandora/services/discount_service.dart';
import 'package:baul_pandora/services/exchange_rate_service.dart';
import 'package:baul_pandora/services/favorites_service.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

import 'product_details_model.dart';
export 'product_details_model.dart';

/// Detalle de Producto (PDP) estilo Stitch:
/// - Desktop (>= 960px): Split 50/50 con galería + miniaturas + zoom a la izquierda y Buy Box completo a la derecha.
/// - Móvil: Galería limpia arriba, Buy Box completo y barra fija inferior con precio + Agregar al carrito.
class ProductDetailsWidget extends StatefulWidget {
  const ProductDetailsWidget({
    super.key,
    this.productRef,
    this.productId,
  });

  final ProductosRow? productRef;
  final String? productId;

  static String routeName = 'productDetails';
  static String routePath = '/productDetails';

  @override
  State<ProductDetailsWidget> createState() => _ProductDetailsWidgetState();
}

class _ProductDetailsWidgetState extends State<ProductDetailsWidget> {
  late ProductDetailsModel _model;
  late PageController _imagePageController;
  Timer? _autoSlideTimer;
  bool _userInteractedWithSlider = false;
  ProductosRow? _resolvedProduct;
  bool _isLoadingProduct = false;
  int _selectedQty = 1;
  double _effectiveRate = 0.0;
  List<DiscountRule> _activeDiscounts = [];

  ProductosRow? get _baseProduct => _resolvedProduct ?? widget.productRef;

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => ProductDetailsModel());
    _imagePageController = PageController(initialPage: 0);

    _bootstrapMeta();
    if (widget.productRef != null) {
      _resolvedProduct = widget.productRef;
      if (!widget.productRef!.data.containsKey('descripcion')) {
        _loadProductById(widget.productRef!.id);
      } else {
        _loadVariations();
        _loadRelatedProducts();
      }
    } else if (widget.productId != null && widget.productId!.trim().isNotEmpty) {
      _loadProductById(widget.productId!.trim());
    }

    _setupAutoSlideTimer();
  }

  Future<void> _bootstrapMeta() async {
    final store = StoreThemeService.instance.currentStore;
    final storeId = store?.id ?? FFAppState().activeStoreId;
    final rate =
        await ExchangeRateService.instance.getEffectiveRateForStore(store);
    List<DiscountRule> rules = [];
    if (storeId.isNotEmpty) {
      rules = await DiscountService.instance.getActiveRulesForStore(storeId);
    }
    if (!mounted) return;
    setState(() {
      _effectiveRate = rate;
      _activeDiscounts = rules;
    });
  }

  Future<void> _loadProductById(String id) async {
    setState(() => _isLoadingProduct = true);
    try {
      final rows = await ProductosTable().queryRows(
        queryFn: (q) {
          var query = q.eq('id', id).eq('activo', true);
          if (FFAppState().activeStoreId.isNotEmpty) {
            query = query.eq('tienda_id', FFAppState().activeStoreId);
          }
          return query;
        },
        limit: 1,
      );
      if (!mounted) return;
      setState(() {
        _resolvedProduct = rows.firstOrNull;
        _isLoadingProduct = false;
      });
      if (_resolvedProduct != null) {
        await _loadVariations();
        await _loadRelatedProducts();
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingProduct = false);
    }
  }

  Future<void> _loadRelatedProducts() async {
    final base = _baseProduct;
    if (base == null) return;
    final storeId = base.tiendaId?.isNotEmpty == true
        ? base.tiendaId!
        : FFAppState().activeStoreId;
    if (storeId.isEmpty) return;
    final categorias = base.categorias;
    if (categorias.isEmpty) return;

    try {
      final allProducts = await ProductosTable().queryRows(
        queryFn: (query) => query
            .eq('tienda_id', storeId)
            .eq('activo', true)
            .overlaps('categorias', categorias)
            .neq('id', base.id)
            .eq('es_variacion', false),
        limit: 8,
      );
      if (mounted) {
        setState(() => _model.relatedProducts = allProducts);
      }
    } catch (e) {
      debugPrint('Error cargando relacionados: $e');
    }
  }

  Future<void> _loadVariations() async {
    final base = _baseProduct;
    if (base == null) return;

    _model.currentActiveProduct = base;
    _model.combinedImages = [...(base.imagePath ?? const <String>[])];

    final storeId = base.tiendaId?.isNotEmpty == true
        ? base.tiendaId!
        : FFAppState().activeStoreId;

    final variaciones = await ProductosTable().queryRows(queryFn: (q) {
      var query = q.eq('activo', true);
      if (storeId.isNotEmpty) {
        query = query.eq('tienda_id', storeId);
      }
      if (base.idWoo != null) {
        return query.eq('parent_id_woo', base.idWoo!);
      } else {
        return query.eq('parent_id', base.id);
      }
    });

    if (variaciones.isEmpty) {
      if (mounted) setState(() {});
      return;
    }

    final Map<String, Set<String>> extractedAttributes = {};
    for (final v in variaciones) {
      for (final img in (v.imagePath ?? const <String>[])) {
        if (!_model.combinedImages.contains(img)) {
          _model.combinedImages.add(img);
        }
      }
      final attrs = _extractAttrMap(v.atributos);
      attrs.forEach((k, val) {
        extractedAttributes.putIfAbsent(k, () => {}).add(val);
      });
    }

    if (!mounted) return;
    setState(() {
      _model.variaciones = variaciones;
      _model.availableAttributes = extractedAttributes;
      extractedAttributes.forEach((key, values) {
        if (values.isNotEmpty) {
          _model.selectedAttributes[key] = values.first;
        }
      });
      _updateActiveProductBasedOnSelection();
    });
  }

  Map<String, String> _extractAttrMap(dynamic raw) {
    final result = <String, String>{};
    if (raw is Map) {
      raw.forEach((k, v) => result[k.toString()] = v.toString());
    } else if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final name = item['name']?.toString() ?? item['key']?.toString();
          final opt = item['option']?.toString() ?? item['value']?.toString();
          if (name != null && opt != null) {
            result[name] = opt;
          }
        }
      }
    }
    return result;
  }

  bool _isOptionInStock(String attrName, String optionValue) {
    if (_model.variaciones.isEmpty) return true;
    for (final v in _model.variaciones) {
      final attrs = _extractAttrMap(v.atributos);
      if (attrs[attrName] == optionValue && (v.stock ?? 0) > 0) {
        return true;
      }
    }
    return false;
  }

  void _updateActiveProductBasedOnSelection() {
    ProductosRow? matched;
    for (final v in _model.variaciones) {
      final attrs = _extractAttrMap(v.atributos);
      bool allMatch = true;
      for (final entry in _model.selectedAttributes.entries) {
        if (attrs[entry.key] != entry.value) {
          allMatch = false;
          break;
        }
      }
      if (allMatch) {
        matched = v;
        break;
      }
    }

    final active = matched ?? _baseProduct;
    _model.currentActiveProduct = active;

    final maxStock = active?.stock ?? 0;
    if (maxStock <= 0) {
      _selectedQty = 0;
    } else {
      _selectedQty = _selectedQty.clamp(1, maxStock);
    }

    // Sincronizar galería con la foto de la variante si existe
    final activeImgs = active?.imagePath ?? const <String>[];
    if (activeImgs.isNotEmpty) {
      final imgIdx = _model.combinedImages.indexOf(activeImgs.first);
      if (imgIdx != -1) {
        _model.index = imgIdx;
        if (_imagePageController.hasClients) {
          _imagePageController.animateToPage(
            imgIdx,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      }
    }
  }

  void _setupAutoSlideTimer() {
    _autoSlideTimer?.cancel();
    _autoSlideTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted ||
          !_imagePageController.hasClients ||
          _userInteractedWithSlider) {
        return;
      }
      final images = _galleryImages;
      if (images.length <= 1) return;
      final next = (_model.index + 1) % images.length;
      _imagePageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  List<String> get _galleryImages {
    if (_model.combinedImages.isNotEmpty) return _model.combinedImages;
    return _baseProduct?.imagePath ?? [];
  }

  void _copyShareProductLink(ProductosRow product) {
    final store = StoreThemeService.instance.currentStore;
    final slug = store?.slug.isNotEmpty == true
        ? store!.slug
        : FFAppState().activeStoreSlug;
    final url = slug.isNotEmpty
        ? StoreService.buildPublicProductUrl(
            slug,
            product.id,
            customDomain: (store?.estadoDominio == 'conectado' ||
                    store?.estadoDominio == 'activo')
                ? store?.dominioPersonalizado
                : null,
          )
        : 'https://bottekia.com/productDetails?productId=${product.id}';
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Enlace del producto copiado al portapapeles.'),
        backgroundColor: Color(0xFF16A34A),
      ),
    );
  }

  Future<void> _askViaWhatsApp(StoreData store, ProductosRow product) async {
    final phone =
        store.telefonoContacto?.replaceAll(RegExp(r'[^0-9]'), '') ?? '';
    if (phone.isEmpty) return;
    final msg =
        '¡Hola ${store.nombre}! Tengo una consulta sobre el producto "${product.nombre ?? ''}" (${ExchangeRateService.formatUsd(product.precio ?? 0)}).';
    final uri = Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(msg)}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _openLightbox(String imageUrl) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black87,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            InteractiveViewer(
              minScale: 0.75,
              maxScale: 4.0,
              child: Center(
                child: BottekiaNetworkImage(
                  imageUrl: imageUrl,
                  fit: BoxFit.contain,
                  memCacheWidth: 1400,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: IconButton(
                icon: const CircleAvatar(
                  backgroundColor: Colors.black54,
                  child: Icon(Icons.close_rounded, color: Colors.white),
                ),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addCurrentToCart(
    ProductosRow activeProduct,
    double unitPrice,
  ) async {
    final stock = activeProduct.stock ?? 0;
    if (stock <= 0) {
      await FavoritesService.instance.toggleFavorite(activeProduct.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Producto agotado. Lo guardamos en favoritos para avisarte cuando vuelva.'),
        ),
      );
      return;
    }

    final qty = _selectedQty.clamp(1, stock);
    for (int i = 0; i < qty; i++) {
      await CartService.instance.addItem(activeProduct.id, unitPrice);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Agregaste $qty × "${activeProduct.nombre ?? 'Producto'}" al carrito.',
        ),
        backgroundColor: FlutterFlowTheme.of(context).success,
        action: SnackBarAction(
          label: 'Ver carrito',
          textColor: Colors.white,
          onPressed: () => context.pushNamed(FullCartViewWidget.routeName),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _autoSlideTimer?.cancel();
    _imagePageController.dispose();
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<FFAppState>();
    final theme = FlutterFlowTheme.of(context);
    final store = StoreThemeService.instance.currentStore;
    final userRow = AppStateNotifier.instance.currentUserRow;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isDesktop = screenWidth >= 960;

    if (_isLoadingProduct) {
      return Scaffold(
        backgroundColor: theme.primaryBackground,
        body: Center(child: CircularProgressIndicator(color: theme.primary)),
      );
    }

    final activeProduct = _model.currentActiveProduct ?? _baseProduct;
    if (activeProduct == null) {
      return Scaffold(
        backgroundColor: theme.primaryBackground,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: theme.secondaryBackground,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: theme.alternate),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline_rounded,
                      size: 52, color: theme.error),
                  const SizedBox(height: 12),
                  Text(
                    'No se pudo cargar el producto',
                    style: GoogleFonts.interTight(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: theme.primaryText,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Es posible que este artículo haya sido retirado o ya no esté disponible.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                        fontSize: 13.5, color: theme.secondaryText),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () => context.goNamed(MainHomePageWidget.routeName),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.primary,
                      foregroundColor: theme.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Volver al catálogo'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final basePrice = activeProduct.precio ?? 0.0;
    final stock = activeProduct.stock ?? 0;
    final outOfStock = stock <= 0;
    final lowStock = stock > 0 && stock <= 5;
    final isFav = appState.itemsFavoritos.contains(activeProduct.id);

    final promo = DiscountService.evaluateProductPrice(
      originalPrice: basePrice,
      productId: activeProduct.id,
      productCategoryIds: activeProduct.categorias,
      rules: _activeDiscounts,
      userId: userRow?.id,
      userLoyaltyPoints: userRow?.puntosLealtad ?? 0,
    );
    final displayPrice =
        promo.hasDiscount && !promo.isBundlePromo ? promo.finalPrice : basePrice;
    final showDual = (store?.mostrarDobleMoneda ?? true) && _effectiveRate > 0;
    final vesText =
        showDual ? ExchangeRateService.formatVes(displayPrice, _effectiveRate) : '';
    final relatedProducts = _model.relatedProducts ?? const <ProductosRow>[];

    return Scaffold(
      backgroundColor: theme.primaryBackground,
      bottomNavigationBar: !isDesktop
          ? _buildMobileBottomBar(
              theme: theme,
              activeProduct: activeProduct,
              displayPrice: displayPrice,
              vesText: vesText,
              outOfStock: outOfStock,
            )
          : null,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.only(bottom: isDesktop ? 40 : 24),
          child: Column(
            children: [
              if (isDesktop)
                wrapWithModel(
                  model: _model.topNavModel,
                  updateCallback: () => safeSetState(() {}),
                  child: const TopNavWidget(),
                )
              else
                _buildMobileTopBar(
                  theme: theme,
                  activeProduct: activeProduct,
                  isFav: isFav,
                  cartCount: appState.itemsCarrito.length,
                ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1220),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: isDesktop ? 24 : 16,
                      vertical: isDesktop ? 16 : 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isDesktop)
                          _buildDesktopBreadcrumbs(theme, activeProduct),
                        if (isDesktop)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 5,
                                child: _buildGallerySection(theme, isDesktop),
                              ),
                              const SizedBox(width: 28),
                              Expanded(
                                flex: 5,
                                child: _buildBuyBox(
                                  theme: theme,
                                  store: store,
                                  activeProduct: activeProduct,
                                  promo: promo,
                                  basePrice: basePrice,
                                  displayPrice: displayPrice,
                                  vesText: vesText,
                                  stock: stock,
                                  outOfStock: outOfStock,
                                  lowStock: lowStock,
                                  isFav: isFav,
                                  isDesktop: isDesktop,
                                ),
                              ),
                            ],
                          )
                        else ...[
                          _buildGallerySection(theme, false),
                          const SizedBox(height: 16),
                          _buildBuyBox(
                            theme: theme,
                            store: store,
                            activeProduct: activeProduct,
                            promo: promo,
                            basePrice: basePrice,
                            displayPrice: displayPrice,
                            vesText: vesText,
                            stock: stock,
                            outOfStock: outOfStock,
                            lowStock: lowStock,
                            isFav: isFav,
                            isDesktop: false,
                          ),
                        ],
                        if (relatedProducts.isNotEmpty) ...[
                          const SizedBox(height: 32),
                          Text(
                            'También te puede interesar',
                            style: GoogleFonts.interTight(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: theme.primaryText,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 94,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: relatedProducts.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 12),
                              itemBuilder: (context, idx) {
                                return BottekiaProductCard(
                                  product: relatedProducts[idx],
                                  mode: BottekiaCardMode.compactHorizontal,
                                  activeDiscounts: _activeDiscounts,
                                  effectiveRate: _effectiveRate,
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileTopBar({
    required FlutterFlowTheme theme,
    required ProductosRow activeProduct,
    required bool isFav,
    required int cartCount,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        border: Border(bottom: BorderSide(color: theme.alternate)),
      ),
      child: Row(
        children: [
          TextButton.icon(
            onPressed: () {
              if (Navigator.canPop(context)) {
                context.safePop();
              } else {
                context.goNamed(MainHomePageWidget.routeName);
              }
            },
            icon: Icon(Icons.arrow_back_rounded,
                size: 20, color: theme.primaryText),
            label: Text(
              'Catálogo',
              style: GoogleFonts.inter(
                fontWeight: FontWeight.w600,
                color: theme.primaryText,
              ),
            ),
          ),
          const Spacer(),
          IconButton(
            onPressed: () =>
                FavoritesService.instance.toggleFavorite(activeProduct.id),
            icon: Icon(
              isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: isFav ? theme.error : theme.primaryText,
            ),
          ),
          IconButton(
            onPressed: () => _copyShareProductLink(activeProduct),
            icon: Icon(Icons.share_outlined, color: theme.primaryText),
          ),
          Stack(
            children: [
              IconButton(
                onPressed: () =>
                    context.pushNamed(FullCartViewWidget.routeName),
                icon: Icon(Icons.shopping_bag_outlined,
                    color: theme.primaryText),
              ),
              if (cartCount > 0)
                Positioned(
                  right: 4,
                  top: 4,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: theme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$cartCount',
                      style: TextStyle(
                        color: theme.onPrimary,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopBreadcrumbs(
    FlutterFlowTheme theme,
    ProductosRow activeProduct,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          InkWell(
            onTap: () => context.goNamed(MainHomePageWidget.routeName),
            child: Text(
              'Inicio',
              style: GoogleFonts.inter(
                  fontSize: 13, color: theme.secondaryText),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.chevron_right_rounded,
                size: 16, color: theme.secondaryText),
          ),
          Flexible(
            child: Text(
              activeProduct.nombre ?? 'Detalle de producto',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: theme.primaryText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGallerySection(FlutterFlowTheme theme, bool isDesktop) {
    final images = _galleryImages;
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Container(
            height: isDesktop ? 480 : 340,
            width: double.infinity,
            decoration: BoxDecoration(
              color: theme.secondaryBackground,
              border: Border.all(color: theme.alternate),
              borderRadius: BorderRadius.circular(18),
            ),
            child: images.isEmpty
                ? Center(
                    child: Icon(Icons.image_not_supported_outlined,
                        size: 54, color: theme.secondaryText),
                  )
                : Stack(
                    children: [
                      PageView.builder(
                        controller: _imagePageController,
                        itemCount: images.length,
                        onPageChanged: (i) {
                          setState(() {
                            _model.index = i;
                            _userInteractedWithSlider = true;
                          });
                        },
                        itemBuilder: (context, idx) => GestureDetector(
                          onTap: () => _openLightbox(images[idx]),
                          child: BottekiaNetworkImage(
                            imageUrl: images[idx],
                            fit: BoxFit.cover,
                            memCacheWidth: 1000,
                          ),
                        ),
                      ),
                      if (images.length > 1)
                        Positioned(
                          bottom: 12,
                          left: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${_model.index + 1} / ${images.length}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        bottom: 12,
                        right: 12,
                        child: InkWell(
                          onTap: () =>
                              _openLightbox(images[_model.index.clamp(0, images.length - 1)]),
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: theme.secondaryBackground
                                  .withValues(alpha: 0.92),
                              shape: BoxShape.circle,
                              border: Border.all(color: theme.alternate),
                            ),
                            child: Icon(Icons.zoom_in_rounded,
                                size: 20, color: theme.primaryText),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        if (images.length > 1) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: images.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, idx) {
                final selected = _model.index == idx;
                return InkWell(
                  onTap: () {
                    setState(() {
                      _model.index = idx;
                      _userInteractedWithSlider = true;
                    });
                    _imagePageController.animateToPage(
                      idx,
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOut,
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 76,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected ? theme.primary : theme.alternate,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: BottekiaNetworkImage(
                      imageUrl: images[idx],
                      fit: BoxFit.cover,
                      memCacheWidth: 200,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBuyBox({
    required FlutterFlowTheme theme,
    required StoreData? store,
    required ProductosRow activeProduct,
    required ProductDiscountResult promo,
    required double basePrice,
    required double displayPrice,
    required String vesText,
    required int stock,
    required bool outOfStock,
    required bool lowStock,
    required bool isFav,
    required bool isDesktop,
  }) {
    final stockBg = outOfStock
        ? theme.errorContainer
        : (lowStock ? theme.warningContainer : theme.successContainer);
    final stockFg = outOfStock
        ? theme.onErrorContainer
        : (lowStock ? theme.onWarningContainer : theme.onSuccessContainer);
    final stockText = outOfStock
        ? 'Agotado'
        : (lowStock ? '¡Últimas $stock unidades!' : 'Disponible ($stock uds)');

    final hasWhatsApp = store != null &&
        store.whatsappActivo &&
        store.telefonoContacto != null &&
        store.telefonoContacto!.trim().isNotEmpty;

    return Container(
      padding: EdgeInsets.all(isDesktop ? 24 : 16),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.alternate),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: stockBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  stockText,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: stockFg,
                  ),
                ),
              ),
              const Spacer(),
              if (activeProduct.sku != null &&
                  activeProduct.sku!.trim().isNotEmpty)
                Text(
                  'SKU: ${activeProduct.sku}',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: theme.secondaryText,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            activeProduct.nombre ?? 'Producto',
            style: GoogleFonts.interTight(
              fontSize: isDesktop ? 26 : 22,
              fontWeight: FontWeight.w700,
              color: theme.primaryText,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 14),
          // Caja de precio dual USD + Bs. BCV con botón Copiar Bs.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.primaryBackground,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: theme.alternate),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      ExchangeRateService.formatUsd(displayPrice),
                      style: GoogleFonts.interTight(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: theme.primaryText,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (promo.hasDiscount && !promo.isBundlePromo)
                      Text(
                        ExchangeRateService.formatUsd(basePrice),
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          color: theme.secondaryText,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    if (promo.hasDiscount)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: theme.error,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          promo.promoName.isNotEmpty
                              ? '${promo.badgeLabel} · ${promo.promoName}'
                              : promo.badgeLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                if (vesText.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '$vesText • Tasa ${store?.tasaModo == 'manual' ? 'Tienda' : 'BCV'} (${ExchangeRateService.formatRate(_effectiveRate)})',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: theme.secondaryText,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          final rawBs =
                              (displayPrice * _effectiveRate).toStringAsFixed(2);
                          Clipboard.setData(ClipboardData(text: rawBs));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Monto copiado: Bs. $rawBs'),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                        icon: Icon(Icons.copy_rounded,
                            size: 14, color: theme.primary),
                        label: Text(
                          'Copiar Bs.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: theme.primary,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // Selectores de variaciones (Talla / Color)
          if (_model.availableAttributes.isNotEmpty) ...[
            const SizedBox(height: 16),
            for (final entry in _model.availableAttributes.entries) ...[
              Text(
                '${entry.key}: ${_model.selectedAttributes[entry.key] ?? ''}',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: theme.primaryText,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: entry.value.map((opt) {
                  final selected = _model.selectedAttributes[entry.key] == opt;
                  final inStock = _isOptionInStock(entry.key, opt);
                  return InkWell(
                    onTap: () {
                      setState(() {
                        _model.selectedAttributes[entry.key] = opt;
                        _updateActiveProductBasedOnSelection();
                      });
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: selected
                            ? theme.storeContainer
                            : theme.secondaryBackground,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected ? theme.primary : theme.alternate,
                          width: selected ? 1.8 : 1.0,
                        ),
                      ),
                      child: Text(
                        opt,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: inStock
                              ? (selected ? theme.primary : theme.primaryText)
                              : theme.secondaryText,
                          decoration: inStock
                              ? TextDecoration.none
                              : TextDecoration.lineThrough,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
            ],
          ],

          // Acciones principales (Desktop muestra cantidad + botón principal aquí)
          if (isDesktop) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                if (!outOfStock) ...[
                  Container(
                    height: 46,
                    decoration: BoxDecoration(
                      color: theme.primaryBackground,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: theme.alternate),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          onPressed: _selectedQty > 1
                              ? () => setState(() => _selectedQty--)
                              : null,
                          icon: const Icon(Icons.remove_rounded, size: 18),
                        ),
                        Text(
                          '$_selectedQty',
                          style: GoogleFonts.interTight(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: theme.primaryText,
                          ),
                        ),
                        IconButton(
                          onPressed: _selectedQty < stock
                              ? () => setState(() => _selectedQty++)
                              : null,
                          icon: const Icon(Icons.add_rounded, size: 18),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: () =>
                          _addCurrentToCart(activeProduct, displayPrice),
                      icon: Icon(
                        outOfStock
                            ? Icons.notifications_none_rounded
                            : Icons.add_shopping_cart_rounded,
                        size: 18,
                      ),
                      label: Text(
                        outOfStock
                            ? 'Agotado · Avisarme al volver'
                            : 'Agregar al carrito',
                        style: const TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.w700),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            outOfStock ? theme.secondaryText : theme.primary,
                        foregroundColor: theme.onPrimary,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],

          // Acciones secundarias (Favorito, Compartir, Apartar, WhatsApp)
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (isDesktop)
                OutlinedButton.icon(
                  onPressed: () =>
                      FavoritesService.instance.toggleFavorite(activeProduct.id),
                  icon: Icon(
                    isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    size: 16,
                    color: isFav ? theme.error : theme.primaryText,
                  ),
                  label: Text(isFav ? 'En favoritos' : 'Favorito'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.primaryText,
                    side: BorderSide(color: theme.alternate),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              if (isDesktop)
                OutlinedButton.icon(
                  onPressed: () => _copyShareProductLink(activeProduct),
                  icon: const Icon(Icons.share_outlined, size: 16),
                  label: const Text('Compartir'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.primaryText,
                    side: BorderSide(color: theme.alternate),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              if ((store?.permiteApartados ?? false) && !outOfStock)
                OutlinedButton.icon(
                  onPressed: () {
                    context.pushNamed(
                      ApartadoPaymentPage.routeName,
                      queryParameters: {
                        'productIdsJson': jsonEncode([activeProduct.id]),
                        'productDetailsJson': jsonEncode([
                          {
                            'id': activeProduct.id,
                            'cantidad': _selectedQty.clamp(1, stock),
                            'precio': displayPrice,
                            'nombre': activeProduct.nombre ?? 'Producto',
                          }
                        ]),
                      },
                    );
                  },
                  icon: const Icon(Icons.savings_outlined, size: 16),
                  label: Text(
                    'Apartar (${ExchangeRateService.formatUsd(store!.apartadoReservaMinima)})',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.primaryText,
                    side: BorderSide(color: theme.alternate),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              if (hasWhatsApp)
                ElevatedButton.icon(
                  onPressed: () => _askViaWhatsApp(store, activeProduct),
                  icon: const Icon(Icons.chat_rounded, size: 16),
                  label: const Text('Preguntar'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.whatsappGreen,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
            ],
          ),

          // Descripción
          if (activeProduct.descripcion != null &&
              activeProduct.descripcion!.trim().isNotEmpty) ...[
            const SizedBox(height: 18),
            Divider(color: theme.alternate, height: 1),
            const SizedBox(height: 14),
            Text(
              'Descripción del producto',
              style: GoogleFonts.interTight(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: theme.primaryText,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              activeProduct.descripcion!.trim(),
              style: GoogleFonts.inter(
                fontSize: 14,
                color: theme.secondaryText,
                height: 1.5,
              ),
            ),
          ],

          // Nota de envíos de la tienda
          if (store != null &&
              (store.notaEnvio.isNotEmpty ||
                  store.envioNacional ||
                  store.deliveryLocal)) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.primaryBackground,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.alternate),
              ),
              child: Row(
                children: [
                  Icon(Icons.local_shipping_outlined,
                      size: 18, color: theme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      store.notaEnvio.isNotEmpty
                          ? store.notaEnvio
                          : 'Envíos nacionales por MRW, Zoom, Tealca o Domesa${store.retiroTienda ? " y retiro en tienda física" : ""}.',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        color: theme.secondaryText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMobileBottomBar({
    required FlutterFlowTheme theme,
    required ProductosRow activeProduct,
    required double displayPrice,
    required String vesText,
    required bool outOfStock,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        border: Border(top: BorderSide(color: theme.alternate)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ExchangeRateService.formatUsd(displayPrice),
                  style: GoogleFonts.interTight(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: theme.primaryText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (vesText.isNotEmpty)
                  Text(
                    vesText,
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      color: theme.secondaryText,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: SizedBox(
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: () =>
                      _addCurrentToCart(activeProduct, displayPrice),
                  icon: Icon(
                    outOfStock
                        ? Icons.notifications_none_rounded
                        : Icons.add_shopping_cart_rounded,
                    size: 18,
                  ),
                  label: Text(
                    outOfStock ? 'Agotado · Avisarme' : 'Agregar al carrito',
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        outOfStock ? theme.secondaryText : theme.primary,
                    foregroundColor: theme.onPrimary,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
