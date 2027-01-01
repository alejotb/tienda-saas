import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:baul_pandora/auth/supabase_auth/auth_util.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/components/barcode_scanner_modal.dart' as baul_pandora;
import 'package:baul_pandora/components/cached_product_image.dart';
import 'package:baul_pandora/components/legal/legal_links_footer.dart';
import 'package:baul_pandora/components/product_card/bottekia_product_card.dart';
import 'package:baul_pandora/components/store_ad_banner.dart';
import 'package:baul_pandora/components/top_nav/top_nav_widget.dart';
import 'package:baul_pandora/dropdowns/dropdown_categorias_destacadas/dropdown_categorias_destacadas_widget.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/pages/main_home_page/components/product_list_area.dart';
import 'package:baul_pandora/pages/product_details/product_details_widget.dart';
import 'package:baul_pandora/pages/search_results/components/search_sidebar_filters.dart';
import 'package:baul_pandora/pages/storefront/storefront_resolver_page.dart';
import 'package:baul_pandora/services/ai/ai_product_service.dart';
import 'package:baul_pandora/services/cart_service.dart';
import 'package:baul_pandora/services/discount_service.dart';
import 'package:baul_pandora/services/exchange_rate_service.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

import 'main_home_page_model.dart';
export 'main_home_page_model.dart';

/// Portada Pública Modular y Reordenable de Bottekia (Diseño Stitch Desktop & Móvil).
/// Renderiza en un único `CustomScrollView` fluido los 8 bloques configurados por
/// el administrador en `store.seccionesPortada`, con paginación de 24 productos,
/// doble moneda USD + Bs. BCV y promociones automáticas en vivo.
class MainHomePageWidget extends StatefulWidget {
  const MainHomePageWidget({super.key});

  static String routeName = 'mainHomePage';
  static String routePath = '/mainHomePage';

  @override
  State<MainHomePageWidget> createState() => _MainHomePageWidgetState();
}

class _MainHomePageWidgetState extends State<MainHomePageWidget> {
  static const int _pageSize = 24;

  late MainHomePageModel _model;
  final scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<ProductosRow> _products = [];
  List<ProductosRow> _newArrivals = [];
  List<CategoriasRow> _categories = [];
  List<DiscountRule> _activeDiscounts = [];
  Map<String, String> _categoryNamesById = {};

  double _effectiveRate = 0.0;
  int _offset = 0;
  int _totalProductsCount = 0;
  bool _hasMore = true;
  bool _isLoadingInitial = true;
  bool _isLoadingMore = false;
  String _sortBy = 'recientes'; // recientes, precio_asc, precio_desc, nombre
  String? _userLayoutOverride; // permite al comprador alternar Clásico / Boutique / Express
  String _loadedStoreKey = '';
  int _requestToken = 0;

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => MainHomePageModel());

    SchedulerBinding.instance.addPostFrameCallback((_) async {
      await _bootstrapStorefront();
    });
  }

  Future<void> _bootstrapStorefront() async {
    final activeStoreId = FFAppState().activeStoreId;
    if (activeStoreId.isNotEmpty &&
        (StoreThemeService.instance.currentStore == null ||
            StoreThemeService.instance.currentStore!.id != activeStoreId)) {
      final store = await StoreService.instance.getStoreById(activeStoreId);
      if (store != null) {
        StoreThemeService.instance.setStore(store);
      }
    }

    if (loggedIn) {
      await CartService.instance.fetchRemoteCart();
      final cachedUser = AppStateNotifier.instance.currentUserRow;
      if (cachedUser != null) {
        _model.usuario = [cachedUser];
        _model.favoritos = cachedUser.favoriteItems.toList().cast<String>();
      }
    }

    await _loadStoreMetaAndCatalog(reset: true);
  }

  Future<void> _loadStoreMetaAndCatalog({required bool reset}) async {
    final store = StoreThemeService.instance.currentStore;
    final storeId = store?.id ?? FFAppState().activeStoreId;

    // 1) Tasa efectiva (BCV automática por defecto o manual si la tienda la activó)
    final rate = await ExchangeRateService.instance.getEffectiveRateForStore(store);
    if (mounted) {
      setState(() => _effectiveRate = rate);
    }

    if (storeId.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoadingInitial = false;
          _products.clear();
          _newArrivals = [];
          _categories = [];
          _activeDiscounts = [];
        });
      }
      return;
    }

    // 2) Metadatos de tienda (categorías, promociones activas, novedades) una vez por tienda
    if (_loadedStoreKey != storeId) {
      _loadedStoreKey = storeId;
      await Future.wait([
        _loadCategories(storeId),
        _loadActiveDiscounts(storeId),
        _loadNewArrivals(storeId),
      ]);
    }

    // 3) Catálogo paginado (24 en 24)
    await _loadProductsPage(storeId: storeId, reset: reset);
  }

  Future<void> _loadCategories(String storeId) async {
    try {
      final rows = await CategoriasTable().queryRows(
        queryFn: (q) => q
            .eq('tienda_id', storeId)
            .eq('activo', true)
            .order('nombre', ascending: true),
      );
      if (!mounted) return;
      setState(() {
        _categories = rows;
        _categoryNamesById = {
          for (final c in rows) c.id: c.nombre ?? '',
        };
      });
    } catch (e) {
      debugPrint('Error cargando categorías de portada: $e');
    }
  }

  Future<void> _loadActiveDiscounts(String storeId) async {
    try {
      final rules = await DiscountService.instance.getActiveRulesForStore(storeId);
      if (!mounted) return;
      setState(() => _activeDiscounts = rules);
    } catch (e) {
      debugPrint('Error cargando promociones activas: $e');
    }
  }

  Future<void> _loadNewArrivals(String storeId) async {
    try {
      final lastMonth =
          DateTime.now().subtract(const Duration(days: 30)).toIso8601String();
      final res = await SupaFlow.client
          .from('productos')
          .select(kCatalogCardColumns)
          .eq('tienda_id', storeId)
          .eq('activo', true)
          .eq('es_variacion', false)
          .gte('created_at', lastMonth)
          .order('created_at', ascending: false)
          .limit(8);
      if (!mounted) return;
      setState(() {
        _newArrivals = (res as List)
            .map((e) => ProductosRow(Map<String, dynamic>.from(e as Map)))
            .toList();
      });
    } catch (e) {
      debugPrint('Error cargando novedades: $e');
    }
  }

  Future<void> _loadProductsPage({
    required String storeId,
    required bool reset,
  }) async {
    if (!reset && (_isLoadingMore || !_hasMore)) return;

    final int myToken = reset ? ++_requestToken : _requestToken;
    final int start = reset ? 0 : _offset;
    final int end = start + _pageSize - 1;

    if (mounted) {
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
    }

    try {
      var filterQuery = SupaFlow.client
          .from('productos')
          .select(kCatalogCardColumns)
          .eq('tienda_id', storeId)
          .eq('activo', true)
          .eq('es_variacion', false);

      if (_model.selectedCategoryName?.toLowerCase() == 'novedades') {
        final lastMonth =
            DateTime.now().subtract(const Duration(days: 30)).toIso8601String();
        filterQuery = filterQuery.gte('created_at', lastMonth);
      } else if (_model.selectedCategoryId != null &&
          _model.selectedCategoryId!.isNotEmpty) {
        filterQuery = filterQuery.overlaps(
          'categorias',
          [_model.selectedCategoryId!],
        );
      }

      if (reset) {
        // Conteo ligero exacto para mostrar "X de Y productos"
        try {
          var countQuery = SupaFlow.client
              .from('productos')
              .select('id')
              .eq('tienda_id', storeId)
              .eq('activo', true)
              .eq('es_variacion', false);
          if (_model.selectedCategoryName?.toLowerCase() == 'novedades') {
            final lastMonth = DateTime.now()
                .subtract(const Duration(days: 30))
                .toIso8601String();
            countQuery = countQuery.gte('created_at', lastMonth);
          } else if (_model.selectedCategoryId != null &&
              _model.selectedCategoryId!.isNotEmpty) {
            countQuery = countQuery.overlaps(
              'categorias',
              [_model.selectedCategoryId!],
            );
          }
          final countRes = await countQuery.count(CountOption.exact);
          _totalProductsCount = countRes.count;
        } catch (_) {}
      }

      final PostgrestTransformBuilder orderedQuery;
      switch (_sortBy) {
        case 'precio_asc':
          orderedQuery = filterQuery.order('precio', ascending: true);
          break;
        case 'precio_desc':
          orderedQuery = filterQuery.order('precio', ascending: false);
          break;
        case 'nombre':
          orderedQuery = filterQuery.order('nombre', ascending: true);
          break;
        case 'recientes':
        default:
          orderedQuery = filterQuery.order('created_at', ascending: false);
      }

      final response = await orderedQuery.range(start, end);
      if (!mounted || myToken != _requestToken) return;

      final fetched = (response as List)
          .map((e) => ProductosRow(Map<String, dynamic>.from(e as Map)))
          .toList();

      setState(() {
        if (reset) {
          _products
            ..clear()
            ..addAll(fetched);
          _offset = fetched.length;
        } else {
          _products.addAll(fetched);
          _offset += fetched.length;
        }
        _hasMore = fetched.length == _pageSize;
        if (_totalProductsCount < _products.length) {
          _totalProductsCount = _products.length;
        }
        _isLoadingInitial = false;
        _isLoadingMore = false;
      });
    } catch (e) {
      debugPrint('Error cargando catálogo: $e');
      if (!mounted || myToken != _requestToken) return;
      setState(() {
        _isLoadingInitial = false;
        _isLoadingMore = false;
      });
    }
  }

  void _selectCategory({String? id, String? name}) {
    setState(() {
      _model.selectedCategoryId = id;
      _model.selectedCategoryName = name;
    });
    final storeId =
        StoreThemeService.instance.currentStore?.id ?? FFAppState().activeStoreId;
    if (storeId.isNotEmpty) {
      _loadProductsPage(storeId: storeId, reset: true);
    }
  }

  Future<void> _openWhatsAppContact(StoreData store) async {
    final phone = store.telefonoContacto?.replaceAll(RegExp(r'[^0-9]'), '') ?? '';
    if (phone.isEmpty) return;
    final uri = Uri.parse(
      'https://wa.me/$phone?text=${Uri.encodeComponent('¡Hola ${store.nombre}! Tengo una consulta sobre sus productos.')}',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _scanBarcode() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (context) => const baul_pandora.BarcodeScannerModal(),
      ),
    );
    if (code == null || code.isEmpty || !mounted) return;
    final isUuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false,
    ).hasMatch(code);

    final products = await ProductosTable().queryRows(
      queryFn: (q) {
        if (isUuid) {
          q = q.eq('id', code);
        } else {
          q = q.eq('codigo_barras', code);
        }
        if (FFAppState().activeStoreId.isNotEmpty) {
          q = q.eq('tienda_id', FFAppState().activeStoreId);
        }
        return q.limit(1);
      },
    );

    if (!mounted) return;
    if (products.isNotEmpty) {
      final slug = FFAppState().activeStoreSlug;
      if (slug.isNotEmpty) {
        context.pushNamed(
          StorefrontResolverPage.productRouteName,
          pathParameters: {'slug': slug, 'productId': products.first.id},
        );
      } else {
        context.pushNamed(
          ProductDetailsWidget.routeName,
          queryParameters: {
            'productRef': serializeParam(products.first, ParamType.SupabaseRow),
          }.withoutNulls,
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Producto no encontrado con ese código.')),
      );
    }
  }

  Future<void> _searchByPhotoAi() async {
    final picker = ImagePicker();
    final xfile = await picker.pickImage(source: ImageSource.gallery);
    if (xfile == null || !mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Analizando imagen con IA para buscar...')),
    );
    try {
      final bytes = await xfile.readAsBytes();
      final keyword =
          await AIProductService.instance.identifyProductForSearch(bytes);
      if (!mounted) return;
      if (keyword != null && keyword.isNotEmpty) {
        _searchController.text = keyword;
        context.pushNamed(
          'searchResults',
          queryParameters: {'q': keyword}.withoutNulls,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo identificar el producto en la imagen.'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error de IA: ${e.toString().replaceAll('Exception:', '')}'),
        ),
      );
    }
  }

  @override
  void dispose() {
    _model.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<FFAppState>();
    final theme = FlutterFlowTheme.of(context);

    // Si cambió la tienda activa (ej. StoreSelectorModal), recargar automáticamente
    if (appState.activeStoreId.isNotEmpty &&
        appState.activeStoreId != _loadedStoreKey &&
        !_isLoadingInitial) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _bootstrapStorefront();
      });
    }

    return ListenableBuilder(
      listenable: StoreThemeService.instance,
      builder: (context, _) {
        final store = StoreThemeService.instance.currentStore;
        final sections = store?.seccionesPortada ?? kDefaultStorefrontSections;
        final activeLayout = _userLayoutOverride ?? store?.layoutPortada ?? 'clasico';
        final screenWidth = MediaQuery.sizeOf(context).width;
        final isDesktop = screenWidth >= 960;

        // Construir slivers dinámicos según el orden configurado por el administrador
        final List<Widget> dynamicSlivers = [];

        // 0) TopNav siempre arriba del scroll
        dynamicSlivers.add(
          SliverToBoxAdapter(
            child: wrapWithModel(
              model: _model.topNavModel,
              updateCallback: () async => safeSetState(() {}),
              child: const TopNavWidget(),
            ),
          ),
        );

        for (final section in sections) {
          if (!section.visible && !section.isMandatory) continue;
          switch (section.id) {
            case 'barra_anuncio':
              final w = _buildAnnouncementBar(theme, store, isDesktop);
              if (w != null) dynamicSlivers.add(SliverToBoxAdapter(child: w));
              break;
            case 'hero_banner':
              final w = _buildHeroBanner(theme, store, isDesktop);
              if (w != null) {
                dynamicSlivers.add(
                  SliverToBoxAdapter(
                    child: _constrain(w),
                  ),
                );
              }
              break;
            case 'buscador':
              dynamicSlivers.add(
                SliverToBoxAdapter(
                  child: _constrain(_buildSearchSection(theme, store, isDesktop)),
                ),
              );
              break;
            case 'categorias':
              dynamicSlivers.add(
                SliverToBoxAdapter(
                  child: _constrain(_buildCategoriesSection(theme, isDesktop)),
                ),
              );
              break;
            case 'destacados':
              if (_newArrivals.isNotEmpty) {
                dynamicSlivers.add(
                  SliverToBoxAdapter(
                    child: _constrain(_buildNewArrivalsSection(theme)),
                  ),
                );
              }
              break;
            case 'catalogo':
              dynamicSlivers.addAll(
                _buildCatalogSlivers(theme, store, activeLayout, screenWidth),
              );
              break;
            case 'beneficios':
              if (store != null) {
                dynamicSlivers.add(
                  SliverToBoxAdapter(
                    child: _constrain(_buildBenefitsSection(theme, store, isDesktop)),
                  ),
                );
              }
              break;
            case 'contacto':
              if (store != null) {
                dynamicSlivers.add(
                  SliverToBoxAdapter(
                    child: _constrain(_buildContactCard(theme, store, isDesktop)),
                  ),
                );
              }
              break;
          }
        }

        // Pie fijo de Bottekia: StoreAdBanner (solo Plan Gratis) + LegalLinksFooter
        dynamicSlivers.add(
          SliverToBoxAdapter(
            child: Column(
              children: [
                const SizedBox(height: 12),
                _constrain(const StoreAdBanner()),
                const SizedBox(height: 4),
                const LegalLinksFooter(compact: true),
              ],
            ),
          ),
        );

        return GestureDetector(
          onTap: () {
            FocusScope.of(context).unfocus();
            FocusManager.instance.primaryFocus?.unfocus();
          },
          child: Scaffold(
            key: scaffoldKey,
            backgroundColor: theme.primaryBackground,
            drawerScrimColor: Colors.black.withValues(alpha: 0.65),
            drawer: Drawer(
              child: SearchSidebarFilters(
                selectedCategoryId: _model.selectedCategoryId,
                onFiltersApplied: (catId, minP, maxP, sortB, inStock) {
                  scaffoldKey.currentState?.closeDrawer();
                  context.pushNamed(
                    'searchResults',
                    queryParameters: {
                      'category': catId,
                      'minPrice': minP?.toString(),
                      'maxPrice': maxP?.toString(),
                      'sortBy': sortB,
                      'inStockOnly': inStock.toString(),
                    }.withoutNulls,
                  );
                },
              ),
            ),
            body: SafeArea(
              top: true,
              child: RefreshIndicator(
                color: theme.primary,
                onRefresh: () async {
                  _loadedStoreKey = '';
                  await _loadStoreMetaAndCatalog(reset: true);
                },
                child: CustomScrollView(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: dynamicSlivers,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _constrain(Widget child) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: child,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bloque 1: Barra de Anuncio Superior
  // ---------------------------------------------------------------------------
  Widget? _buildAnnouncementBar(
    FlutterFlowTheme theme,
    StoreData? store,
    bool isDesktop,
  ) {
    if (store == null) return null;
    String text = store.textoBarraAnuncio;
    if (text.isEmpty && store.envioGratisMinimo > 0) {
      text =
          'Envíos nacionales gratis en compras mayores a ${ExchangeRateService.formatUsd(store.envioGratisMinimo)}';
    }
    if (text.isEmpty && store.notaEnvio.isNotEmpty) {
      text = store.notaEnvio;
    }
    if (text.isEmpty) {
      if (store.mostrarDobleMoneda && _effectiveRate > 0) {
        text =
            'Paga en USD o Bolívares • Tasa ${store.tasaModo == 'manual' ? 'Tienda' : 'BCV'}: Bs. ${ExchangeRateService.formatRate(_effectiveRate)}';
      } else {
        return null;
      }
    }

    return Container(
      width: double.infinity,
      color: theme.primary,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.local_shipping_outlined,
                size: 15, color: theme.onPrimary),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: isDesktop ? 12.5 : 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.onPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bloque 2: Banner Principal (Hero Split Stitch)
  // ---------------------------------------------------------------------------
  Widget? _buildHeroBanner(
    FlutterFlowTheme theme,
    StoreData? store,
    bool isDesktop,
  ) {
    if (store == null) return null;
    final hasBannerImg =
        store.bannerUrl != null && store.bannerUrl!.trim().isNotEmpty;
    final title = store.tituloBanner.isNotEmpty
        ? store.tituloBanner
        : 'Bienvenido a ${store.nombre}';
    final subtitle = store.subtituloBanner.isNotEmpty
        ? store.subtituloBanner
        : (store.mostrarDobleMoneda
            ? 'Explora nuestro catálogo oficial. Paga en dólares o bolívares a tasa BCV del día.'
            : 'Explora nuestro catálogo oficial con compra directa y atención personalizada.');
    final ctaLabel =
        store.ctaHeroTexto.isNotEmpty ? store.ctaHeroTexto : 'Ver novedades';

    final copyBlock = Padding(
      padding: EdgeInsets.all(isDesktop ? 32 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: theme.storeContainer,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'Tienda Oficial · ${store.nombre}',
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: theme.primary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.interTight(
              fontSize: isDesktop ? 34 : 24,
              fontWeight: FontWeight.w700,
              color: theme.primaryText,
              height: 1.15,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            subtitle,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: isDesktop ? 15 : 13.5,
              color: theme.secondaryText,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () =>
                    _selectCategory(id: null, name: 'Novedades'),
                icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                label: Text(ctaLabel),
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.primary,
                  foregroundColor: theme.onPrimary,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              if (store.permiteApartados)
                OutlinedButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Puedes apartar tus productos desde ${ExchangeRateService.formatUsd(store.apartadoReservaMinima)} por unidad con plazo de hasta ${store.apartadoPlazoDias} días.',
                        ),
                      ),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.primaryText,
                    side: BorderSide(color: theme.alternate),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Aparta desde ${ExchangeRateService.formatUsd(store.apartadoReservaMinima)}',
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    final mediaBlock = hasBannerImg
        ? BottekiaNetworkImage(
            imageUrl: store.bannerUrl,
            fit: BoxFit.cover,
            memCacheWidth: 1200,
          )
        : Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  theme.primary.withValues(alpha: 0.18),
                  theme.secondary.withValues(alpha: 0.08),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Center(
              child: Icon(
                Icons.storefront_rounded,
                size: 64,
                color: theme.primary.withValues(alpha: 0.45),
              ),
            ),
          );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        decoration: BoxDecoration(
          color: theme.secondaryBackground,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: theme.alternate),
        ),
        clipBehavior: Clip.antiAlias,
        child: isDesktop
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 5, child: copyBlock),
                    Expanded(
                      flex: 5,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 260),
                        child: mediaBlock,
                      ),
                    ),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (hasBannerImg)
                    SizedBox(height: 170, child: mediaBlock),
                  copyBlock,
                ],
              ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bloque 3: Buscador Inteligente + QR + IA + Pill Tasa BCV
  // ---------------------------------------------------------------------------
  Widget _buildSearchSection(
    FlutterFlowTheme theme,
    StoreData? store,
    bool isDesktop,
  ) {
    final showRatePill =
        (store?.mostrarDobleMoneda ?? true) && _effectiveRate > 0;
    final rateLabel = store?.tasaModo == 'manual' ? 'Tasa Tienda' : 'Tasa BCV';

    final searchBox = Container(
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.alternate),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Row(
        children: [
          const SizedBox(width: 8),
          Icon(Icons.search_rounded, color: theme.secondaryText, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              style: GoogleFonts.inter(fontSize: 14, color: theme.primaryText),
              decoration: InputDecoration(
                hintText: 'Buscar productos, categorías o SKU...',
                hintStyle:
                    GoogleFonts.inter(fontSize: 14, color: theme.secondaryText),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onSubmitted: (value) {
                if (value.trim().isNotEmpty) {
                  context.pushNamed(
                    'searchResults',
                    queryParameters: {'q': value.trim()}.withoutNulls,
                  );
                }
              },
            ),
          ),
          Tooltip(
            message: 'Escanear código de barras o QR',
            child: TextButton.icon(
              onPressed: _scanBarcode,
              icon: Icon(Icons.qr_code_scanner_rounded,
                  size: 18, color: theme.secondaryText),
              label: isDesktop
                  ? Text('Código',
                      style: GoogleFonts.inter(
                          fontSize: 12.5, color: theme.primaryText))
                  : const SizedBox.shrink(),
              style: TextButton.styleFrom(
                padding: EdgeInsets.symmetric(
                    horizontal: isDesktop ? 10 : 6, vertical: 8),
                minimumSize: Size.zero,
              ),
            ),
          ),
          Tooltip(
            message: 'Buscar producto por foto con IA',
            child: InkWell(
              onTap: _searchByPhotoAi,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? 10 : 8,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: theme.storeContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.photo_camera_outlined,
                        size: 17, color: theme.primary),
                    if (isDesktop) ...[
                      const SizedBox(width: 6),
                      Text(
                        'Buscar por foto IA',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: theme.primary,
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
    );

    final rateBadge = showRatePill
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: theme.secondaryBackground,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: theme.alternate),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.currency_exchange_rounded,
                    size: 16, color: theme.primary),
                const SizedBox(width: 6),
                Text(
                  '$rateLabel: Bs. ${ExchangeRateService.formatRate(_effectiveRate)}',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: theme.primaryText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          )
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: isDesktop && rateBadge != null
          ? Row(
              children: [
                Expanded(child: searchBox),
                const SizedBox(width: 12),
                rateBadge,
              ],
            )
          : searchBox,
    );
  }

  // ---------------------------------------------------------------------------
  // Bloque 4: Explorar Categorías
  // ---------------------------------------------------------------------------
  Widget _buildCategoriesSection(FlutterFlowTheme theme, bool isDesktop) {
    final isAdmin = AppStateNotifier.instance.hasAdminAccess;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Explorar categorías',
                style: GoogleFonts.interTight(
                  fontSize: isDesktop ? 20 : 17,
                  fontWeight: FontWeight.w700,
                  color: theme.primaryText,
                ),
              ),
              const Spacer(),
              if (isAdmin)
                TextButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => const Dialog(
                        child: DropdownCategoriasDestacadasWidget(),
                      ),
                    );
                  },
                  icon: Icon(Icons.edit_outlined, size: 15, color: theme.primary),
                  label: Text(
                    'Destacadas',
                    style: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: theme.primary),
                  ),
                )
              else
                Text(
                  '${_categories.length + 2} colecciones',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: theme.secondaryText,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: isDesktop ? 62 : 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _buildCategoryPill(
                  theme: theme,
                  label: 'Todas',
                  icon: Icons.grid_view_rounded,
                  selected: _model.selectedCategoryId == null &&
                      _model.selectedCategoryName == null,
                  onTap: () => _selectCategory(id: null, name: null),
                  isDesktop: isDesktop,
                ),
                const SizedBox(width: 8),
                _buildCategoryPill(
                  theme: theme,
                  label: 'Novedades',
                  icon: Icons.auto_awesome_rounded,
                  selected: _model.selectedCategoryName?.toLowerCase() == 'novedades',
                  onTap: () => _selectCategory(id: null, name: 'Novedades'),
                  isDesktop: isDesktop,
                ),
                for (final cat in _categories) ...[
                  const SizedBox(width: 8),
                  _buildCategoryPill(
                    theme: theme,
                    label: cat.nombre ?? 'Categoría',
                    icon: Icons.local_offer_outlined,
                    selected: _model.selectedCategoryId == cat.id,
                    onTap: () => _selectCategory(id: cat.id, name: cat.nombre),
                    isDesktop: isDesktop,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryPill({
    required FlutterFlowTheme theme,
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
    required bool isDesktop,
  }) {
    return Material(
      color: selected ? theme.primary : theme.secondaryBackground,
      borderRadius: BorderRadius.circular(isDesktop ? 12 : 999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(isDesktop ? 12 : 999),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: isDesktop ? 16 : 14,
            vertical: isDesktop ? 10 : 8,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(isDesktop ? 12 : 999),
            border: Border.all(
              color: selected ? theme.primary : theme.alternate,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? theme.onPrimary : theme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? theme.onPrimary : theme.primaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bloque 5: Carrusel "Lo más nuevo" (máx. 8 productos)
  // ---------------------------------------------------------------------------
  Widget _buildNewArrivalsSection(FlutterFlowTheme theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Lo más nuevo',
                style: GoogleFonts.interTight(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: theme.primaryText,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.storeContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Últimos 30 días',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: theme.primary,
                  ),
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _selectCategory(id: null, name: 'Novedades'),
                child: Text(
                  'Ver todo',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: theme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 94,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _newArrivals.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                return BottekiaProductCard(
                  product: _newArrivals[index],
                  mode: BottekiaCardMode.compactHorizontal,
                  activeDiscounts: _activeDiscounts,
                  effectiveRate: _effectiveRate,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bloque 6: Catálogo Principal (Slivers con paginación 24/pág y 3 densidades)
  // ---------------------------------------------------------------------------
  List<Widget> _buildCatalogSlivers(
    FlutterFlowTheme theme,
    StoreData? store,
    String activeLayout,
    double screenWidth,
  ) {
    final isDesktop = screenWidth >= 960;
    final headerTitle = _model.selectedCategoryName != null
        ? _model.selectedCategoryName!
        : 'Catálogo completo';

    final headerSliver = SliverToBoxAdapter(
      child: _constrain(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    headerTitle,
                    style: GoogleFonts.interTight(
                      fontSize: isDesktop ? 21 : 18,
                      fontWeight: FontWeight.w700,
                      color: theme.primaryText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: theme.secondaryBackground,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: theme.alternate),
                    ),
                    child: Text(
                      '$_totalProductsCount productos',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.secondaryText,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isDesktop) ...[
                    _buildLayoutToggleBar(theme, activeLayout),
                    const SizedBox(width: 8),
                  ],
                  // Ordenar
                  Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: theme.secondaryBackground,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: theme.alternate),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _sortBy,
                        dropdownColor: theme.secondaryBackground,
                        style: GoogleFonts.inter(
                            fontSize: 12.5, color: theme.primaryText),
                        items: const [
                          DropdownMenuItem(
                              value: 'recientes', child: Text('Más recientes')),
                          DropdownMenuItem(
                              value: 'precio_asc', child: Text('Menor precio')),
                          DropdownMenuItem(
                              value: 'precio_desc', child: Text('Mayor precio')),
                          DropdownMenuItem(
                              value: 'nombre', child: Text('Nombre A–Z')),
                        ],
                        onChanged: (val) {
                          if (val == null || val == _sortBy) return;
                          setState(() => _sortBy = val);
                          final storeId = store?.id ?? FFAppState().activeStoreId;
                          if (storeId.isNotEmpty) {
                            _loadProductsPage(storeId: storeId, reset: true);
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 36,
                    child: OutlinedButton.icon(
                      onPressed: () => scaffoldKey.currentState?.openDrawer(),
                      icon: const Icon(Icons.tune_rounded, size: 15),
                      label: const Text('Filtrar', style: TextStyle(fontSize: 12.5)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.primaryText,
                        backgroundColor: theme.secondaryBackground,
                        side: BorderSide(color: theme.alternate),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (_isLoadingInitial) {
      return [
        headerSliver,
        SliverToBoxAdapter(
          child: _constrain(_buildCatalogShimmer(theme, screenWidth)),
        ),
      ];
    }

    if (_products.isEmpty) {
      return [
        headerSliver,
        SliverToBoxAdapter(
          child: _constrain(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: theme.secondaryBackground,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: theme.alternate),
                ),
                child: Column(
                  children: [
                    Icon(Icons.inventory_2_outlined,
                        size: 48, color: theme.secondaryText),
                    const SizedBox(height: 12),
                    Text(
                      'No encontramos productos en esta selección',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.interTight(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: theme.primaryText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Prueba seleccionando otra categoría o limpiando los filtros.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                          fontSize: 13.5, color: theme.secondaryText),
                    ),
                    if (_model.selectedCategoryId != null ||
                        _model.selectedCategoryName != null) ...[
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () => _selectCategory(id: null, name: null),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.primary,
                          foregroundColor: theme.onPrimary,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text('Ver todo el catálogo'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ];
    }

    final double horizontalInset =
        screenWidth > 1280 ? ((screenWidth - 1280) / 2) + 16 : 16;

    Widget contentSliver;
    if (activeLayout == 'express') {
      contentSliver = SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: horizontalInset),
        sliver: SliverList.separated(
          itemCount: _products.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final p = _products[index];
            return BottekiaProductCard(
              product: p,
              mode: BottekiaCardMode.expressList,
              activeDiscounts: _activeDiscounts,
              effectiveRate: _effectiveRate,
              categoryLabel: _firstCategoryName(p),
            );
          },
        ),
      );
    } else {
      final bool isBoutique = activeLayout == 'boutique';
      final int crossAxisCount;
      final double aspectRatio;
      if (isBoutique) {
        crossAxisCount = screenWidth >= 1100 ? 3 : 2;
        aspectRatio = screenWidth < 520 ? 0.56 : 0.66;
      } else {
        if (screenWidth >= 1180) {
          crossAxisCount = 4;
          aspectRatio = 0.68;
        } else if (screenWidth >= 820) {
          crossAxisCount = 3;
          aspectRatio = 0.66;
        } else {
          crossAxisCount = 2;
          aspectRatio = screenWidth < 400 ? 0.54 : 0.60;
        }
      }

      contentSliver = SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: horizontalInset),
        sliver: SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: isBoutique ? 14 : 12,
            mainAxisSpacing: isBoutique ? 14 : 12,
            childAspectRatio: aspectRatio,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final p = _products[index];
              return BottekiaProductCard(
                product: p,
                mode: isBoutique
                    ? BottekiaCardMode.boutiqueGrid
                    : BottekiaCardMode.classicGrid,
                activeDiscounts: _activeDiscounts,
                effectiveRate: _effectiveRate,
                categoryLabel: _firstCategoryName(p),
              );
            },
            childCount: _products.length,
          ),
        ),
      );
    }

    final List<Widget> result = [headerSliver, contentSliver];

    if (_hasMore) {
      result.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Center(
              child: OutlinedButton.icon(
                onPressed: _isLoadingMore
                    ? null
                    : () {
                        final storeId =
                            store?.id ?? FFAppState().activeStoreId;
                        if (storeId.isNotEmpty) {
                          _loadProductsPage(storeId: storeId, reset: false);
                        }
                      },
                icon: _isLoadingMore
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.primary,
                        ),
                      )
                    : const Icon(Icons.expand_more_rounded, size: 18),
                label: Text(
                  _isLoadingMore
                      ? 'Cargando productos...'
                      : 'Cargar más productos (${_products.length} de $_totalProductsCount)',
                  style: GoogleFonts.inter(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.primaryText,
                  backgroundColor: theme.secondaryBackground,
                  side: BorderSide(color: theme.alternate),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return result;
  }

  Widget _buildLayoutToggleBar(FlutterFlowTheme theme, String activeLayout) {
    Widget chip(String id, String label) {
      final selected = activeLayout == id;
      return InkWell(
        onTap: () => setState(() => _userLayoutOverride = id),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? theme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? theme.onPrimary : theme.secondaryText,
            ),
          ),
        ),
      );
    }

    return Container(
      height: 36,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.alternate),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          chip('clasico', 'Clásico'),
          chip('boutique', 'Boutique'),
          chip('express', 'Express'),
        ],
      ),
    );
  }

  Widget _buildCatalogShimmer(FlutterFlowTheme theme, double screenWidth) {
    final cols = screenWidth >= 1100 ? 4 : (screenWidth >= 700 ? 3 : 2);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: cols * 2,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 0.68,
        ),
        itemBuilder: (_, __) => Container(
          decoration: BoxDecoration(
            color: theme.secondaryBackground,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: theme.alternate),
          ),
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: theme.alternate.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                height: 14,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: theme.alternate.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                height: 16,
                width: 80,
                decoration: BoxDecoration(
                  color: theme.alternate.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                height: 34,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: theme.alternate.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _firstCategoryName(ProductosRow p) {
    for (final id in p.categorias) {
      final name = _categoryNamesById[id];
      if (name != null && name.isNotEmpty) return name;
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Bloque 7: Tira de Confianza (Envíos, Pagos y Apartados — 0 queries extra)
  // ---------------------------------------------------------------------------
  Widget _buildBenefitsSection(
    FlutterFlowTheme theme,
    StoreData store,
    bool isDesktop,
  ) {
    final items = <Map<String, dynamic>>[];
    if (store.envioNacional) {
      items.add({
        'icon': Icons.local_shipping_outlined,
        'title': 'Envíos Nacionales',
        'sub': 'MRW, Zoom, Tealca y Domesa',
      });
    }
    if (store.deliveryLocal) {
      items.add({
        'icon': Icons.delivery_dining_rounded,
        'title': 'Delivery Local',
        'sub': 'Entrega rápida en tu ciudad',
      });
    }
    if (store.retiroTienda) {
      items.add({
        'icon': Icons.storefront_outlined,
        'title': 'Retiro en Tienda',
        'sub': 'Recoge tu pedido sin costo',
      });
    }
    items.add({
      'icon': Icons.verified_user_outlined,
      'title': 'Pagos Verificados',
      'sub': 'Pago Móvil, Zelle, Binance y más',
    });
    if (store.permiteApartados) {
      items.add({
        'icon': Icons.savings_outlined,
        'title': 'Apartados Activos',
        'sub':
            'Reserva desde ${ExchangeRateService.formatUsd(store.apartadoReservaMinima)} (${store.apartadoPlazoDias} días)',
      });
    }
    final displayItems = items.take(4).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cols = constraints.maxWidth >= 900
              ? displayItems.length.clamp(2, 4)
              : (constraints.maxWidth >= 520 ? 2 : 1);
          final tileWidth =
              (constraints.maxWidth - (12 * (cols - 1))) / cols;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: displayItems
                .map(
                  (item) => SizedBox(
                    width: tileWidth,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: theme.secondaryBackground,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: theme.alternate),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: theme.storeContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              item['icon'] as IconData,
                              size: 20,
                              color: theme.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item['title'] as String,
                                  style: GoogleFonts.inter(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: theme.primaryText,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item['sub'] as String,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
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
                )
                .toList(),
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bloque 8: Tarjeta de Contacto y WhatsApp
  // ---------------------------------------------------------------------------
  Widget _buildContactCard(
    FlutterFlowTheme theme,
    StoreData store,
    bool isDesktop,
  ) {
    final hasPhone = store.whatsappActivo &&
        store.telefonoContacto != null &&
        store.telefonoContacto!.trim().isNotEmpty;
    final details = [
      if (store.direccionFisica != null && store.direccionFisica!.trim().isNotEmpty)
        store.direccionFisica!.trim(),
      if (store.horarioAtencion.isNotEmpty) store.horarioAtencion,
      if (store.emailContacto != null && store.emailContacto!.trim().isNotEmpty)
        store.emailContacto!.trim(),
    ].join(' • ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(isDesktop ? 22 : 16),
        decoration: BoxDecoration(
          color: theme.secondaryBackground,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: theme.alternate),
        ),
        child: Wrap(
          spacing: 16,
          runSpacing: 12,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '¿Tienes dudas sobre tallas, pagos o envíos?',
                    style: GoogleFonts.interTight(
                      fontSize: isDesktop ? 18 : 16,
                      fontWeight: FontWeight.w700,
                      color: theme.primaryText,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    details.isNotEmpty
                        ? details
                        : 'Atención directa de ${store.nombre} para ayudarte con tu pedido.',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: theme.secondaryText,
                    ),
                  ),
                ],
              ),
            ),
            if (hasPhone)
              ElevatedButton.icon(
                onPressed: () => _openWhatsAppContact(store),
                icon: const Icon(Icons.chat_rounded, size: 17),
                label: const Text('Escribir por WhatsApp'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.whatsappGreen,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
