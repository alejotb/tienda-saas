import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/components/empty_products/empty_products_widget.dart';
import 'package:baul_pandora/components/loading_list/loading_list_widget.dart';
import 'package:baul_pandora/components/product_grid/product_grid_widget.dart';
import 'package:baul_pandora/components/tarjeta_producto/tarjeta_producto_widget.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/services/store_theme_service.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../main_home_page_model.dart';

/// Columnas ligeras suficientes para renderizar las tarjetas del catálogo sin
/// descargar HTML de descripciones, costos ni atributos completos.
const String kCatalogCardColumns =
    'id, tienda_id, nombre, precio, stock, image_path, categorias, activo, es_variacion, es_variable, created_at';

class ProductListArea extends StatefulWidget {
  const ProductListArea({
    super.key,
    required this.model,
  });

  final MainHomePageModel model;

  @override
  State<ProductListArea> createState() => _ProductListAreaState();
}

class _ProductListAreaState extends State<ProductListArea> {
  static const int _pageSize = 24;

  final List<ProductosRow> _products = [];
  int _offset = 0;
  bool _hasMore = true;
  bool _isLoadingInitial = false;
  bool _isLoadingMore = false;
  String? _loadedQueryKey;
  int _requestToken = 0;

  String _buildQueryKey(String activeStoreId) {
    return '${activeStoreId}_${widget.model.selectedCategoryId ?? ''}_${widget.model.selectedCategoryName ?? ''}';
  }

  void _ensureLoaded(String activeStoreId) {
    final queryKey = _buildQueryKey(activeStoreId);
    if (_loadedQueryKey == queryKey) return;
    _loadedQueryKey = queryKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadPage(activeStoreId: activeStoreId, reset: true);
    });
  }

  Future<void> _loadPage({
    required String activeStoreId,
    required bool reset,
  }) async {
    if (activeStoreId.isEmpty) {
      if (mounted) {
        setState(() {
          _products.clear();
          _offset = 0;
          _hasMore = false;
          _isLoadingInitial = false;
          _isLoadingMore = false;
        });
      }
      return;
    }

    if (!reset && (_isLoadingMore || !_hasMore)) return;

    final int myToken = reset ? ++_requestToken : _requestToken;
    final int start = reset ? 0 : _offset;
    final int end = start + _pageSize - 1;

    setState(() {
      if (reset) {
        _isLoadingInitial = true;
        _products.clear();
        _offset = 0;
        _hasMore = true;
      } else {
        _isLoadingMore = true;
      }
    });

    try {
      var query = SupaFlow.client
          .from('productos')
          .select(kCatalogCardColumns)
          .eq('tienda_id', activeStoreId)
          .eq('activo', true)
          .eq('es_variacion', false);

      if (widget.model.selectedCategoryName?.toLowerCase() == 'novedades') {
        final lastMonth =
            DateTime.now().subtract(const Duration(days: 30)).toIso8601String();
        query = query.gte('created_at', lastMonth);
      } else if (widget.model.selectedCategoryId != null &&
          widget.model.selectedCategoryId!.isNotEmpty) {
        query = query.overlaps('categorias', [widget.model.selectedCategoryId!]);
      }

      final response = await query
          .order('created_at', ascending: false)
          .range(start, end);

      if (!mounted || myToken != _requestToken) return;

      final fetched = (response as List<dynamic>)
          .map((e) => ProductosRow(Map<String, dynamic>.from(e as Map)))
          .toList();

      setState(() {
        if (reset) {
          _products
            ..clear()
            ..addAll(fetched);
        } else {
          _products.addAll(fetched);
        }
        _offset = _products.length;
        _hasMore = fetched.length == _pageSize;
        _isLoadingInitial = false;
        _isLoadingMore = false;
      });
    } catch (e) {
      debugPrint('Error cargando catálogo paginado: $e');
      if (!mounted || myToken != _requestToken) return;
      setState(() {
        _isLoadingInitial = false;
        _isLoadingMore = false;
      });
    }
  }

  Widget _buildFilterHeader(BuildContext context) {
    final countLabel = _hasMore
        ? '${_products.length}+ productos'
        : '${_products.length} productos';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          InkWell(
            onTap: () {
              Scaffold.of(context).openDrawer();
            },
            child: Row(
              children: [
                Icon(Icons.filter_list,
                    color: FlutterFlowTheme.of(context).primaryText),
                const SizedBox(width: 8.0),
                Text(
                  'Filtrar y Ordenar',
                  style: FlutterFlowTheme.of(context).bodyMedium.override(
                        font: GoogleFonts.inter(),
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
          ),
          Text(
            countLabel,
            style: FlutterFlowTheme.of(context).bodySmall.override(
                  font: GoogleFonts.inter(),
                  color: FlutterFlowTheme.of(context).secondaryText,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadMoreFooter(BuildContext context, String activeStoreId) {
    if (!_hasMore) return const SizedBox(height: 16.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20.0, horizontal: 16.0),
      child: Center(
        child: _isLoadingMore
            ? SizedBox(
                width: 28.0,
                height: 28.0,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    FlutterFlowTheme.of(context).primary,
                  ),
                ),
              )
            : OutlinedButton.icon(
                onPressed: () => _loadPage(
                  activeStoreId: activeStoreId,
                  reset: false,
                ),
                icon: const Icon(Icons.expand_more_rounded),
                label: const Text('Cargar más productos'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: FlutterFlowTheme.of(context).primary,
                  side: BorderSide(
                    color: FlutterFlowTheme.of(context).primary,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24.0,
                    vertical: 12.0,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10.0),
                  ),
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeStoreId = FFAppState().activeStoreId.trim();
    if (activeStoreId.isEmpty) {
      return const EmptyProductsWidget();
    }

    _ensureLoaded(activeStoreId);

    final storeLayout =
        StoreThemeService.instance.currentStore?.layoutPortada ?? 'clasico';
    final isWide = MediaQuery.sizeOf(context).width >= 640.0;
    if (_isLoadingInitial && _products.isEmpty) {
      return isWide
          ? const Center(
              child: SizedBox(
                height: 300.0,
                child: LoadingListWidget(),
              ),
            )
          : Center(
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

    if (_products.isEmpty) {
      return const EmptyProductsWidget();
    }

    if (storeLayout == 'express') {
      return _buildProductList(context, activeStoreId);
    }

    return (isWide || storeLayout == 'boutique')
        ? _buildProductGrid(context, activeStoreId, layoutMode: storeLayout)
        : _buildProductList(context, activeStoreId);
  }

  Widget _buildProductGrid(
    BuildContext context,
    String activeStoreId, {
    String layoutMode = 'clasico',
  }) {
    final isBoutique = layoutMode == 'boutique';
    final crossAxisCount = () {
      final width = MediaQuery.sizeOf(context).width;
      if (isBoutique) {
        if (width >= 1200.0) return 3;
        return 2;
      }
      if (width >= 1371.0) return 4;
      if (width >= 768.0) return 3;
      return 2;
    }();

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(0.0, 0.0, 0.0, 32.0),
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _buildFilterHeader(context)),
          SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: isBoutique ? 12.0 : 8.0,
              mainAxisSpacing: isBoutique ? 12.0 : 8.0,
              childAspectRatio: isBoutique ? 0.78 : 0.9,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final product = _products[index];
                return ProductGridWidget(
                  key: Key('prod_grid_${product.id}'),
                  productoRow: product,
                );
              },
              childCount: _products.length,
            ),
          ),
          SliverToBoxAdapter(
            child: _buildLoadMoreFooter(context, activeStoreId),
          ),
        ],
      ),
    );
  }

  Widget _buildProductList(BuildContext context, String activeStoreId) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(0.0, 0.0, 0.0, 32.0),
      child: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(child: Divider(height: 1, thickness: 1)),
          SliverToBoxAdapter(child: _buildFilterHeader(context)),
          const SliverToBoxAdapter(child: Divider(height: 1, thickness: 1)),
          SliverPadding(
            padding: const EdgeInsets.only(top: 8.0),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final product = _products[index];
                  return TarjetaProductoWidget(
                    key: Key('prod_list_${product.id}'),
                    productoRow: product,
                  );
                },
                childCount: _products.length,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _buildLoadMoreFooter(context, activeStoreId),
          ),
        ],
      ),
    );
  }
}
