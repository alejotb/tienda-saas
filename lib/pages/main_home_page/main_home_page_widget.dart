import 'package:baul_pandora/auth/supabase_auth/auth_util.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/services/cart_service.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';
import 'package:baul_pandora/components/cached_product_image.dart';
import 'package:baul_pandora/components/legal/legal_links_footer.dart';
import 'package:baul_pandora/components/store_ad_banner.dart';
import 'package:baul_pandora/components/top_nav/top_nav_widget.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';

import 'components/featured_categories_widget.dart';
import 'components/product_list_area.dart';
import 'package:baul_pandora/components/barcode_scanner_modal.dart' as baul_pandora;
import 'package:baul_pandora/pages/product_details/product_details_widget.dart';
import 'package:baul_pandora/pages/search_results/components/search_sidebar_filters.dart';
import 'package:baul_pandora/pages/storefront/storefront_resolver_page.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:baul_pandora/services/ai/ai_product_service.dart';

import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';
import 'main_home_page_model.dart';
export 'main_home_page_model.dart';

class MainHomePageWidget extends StatefulWidget {
  const MainHomePageWidget({super.key});

  static String routeName = 'mainHomePage';
  static String routePath = '/mainHomePage';

  @override
  State<MainHomePageWidget> createState() => _MainHomePageWidgetState();
}

class _MainHomePageWidgetState extends State<MainHomePageWidget> {
  late MainHomePageModel _model;

  final scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => MainHomePageModel());
    debugPrint('DEBUG: Cart items on Home Page: ${FFAppState().itemsCarrito.map((e) => e.idProducto).toList()}');

    // On page load action.
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      if (FFAppState().activeStoreId.isNotEmpty && StoreThemeService.instance.currentStore == null) {
        final store = await StoreService.instance.getStoreById(FFAppState().activeStoreId);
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
        safeSetState(() {});
      }
    });
  }

  @override
  void dispose() {
    _model.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<FFAppState>();

    return GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
        FocusManager.instance.primaryFocus?.unfocus();
      },
      child: Scaffold(
        key: scaffoldKey,
        backgroundColor: FlutterFlowTheme.of(context).primaryBackground,
        drawerScrimColor: Colors.black.withValues(alpha: 0.8),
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
          child: Column(
            mainAxisSize: MainAxisSize.max,
            children: <Widget>[
              Expanded(
                child: Padding(
                  padding:
                      const EdgeInsetsDirectional.fromSTEB(8.0, 0.0, 8.0, 0.0),
                  child: Container(
                    constraints: const BoxConstraints(
                      maxWidth: 1400.0,
                    ),
                    decoration: BoxDecoration(
                      color: FlutterFlowTheme.of(context).primaryBackground,
                      borderRadius: BorderRadius.circular(12.0),
                      border: Border.all(
                        color: FlutterFlowTheme.of(context).primaryBackground,
                        width: 2.0,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.max,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(
                              0.0, 0.0, 16.0, 0.0),
                          child: Column(
                            mainAxisSize: MainAxisSize.max,
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              wrapWithModel(
                                model: _model.topNavModel,
                                updateCallback: () async { safeSetState(() {}); },
                                child: const TopNavWidget(),
                              ),
                              _buildStoreHeroBanner(context),
                              if (StoreThemeService.instance.currentStore?.mostrarCategorias ?? true)
                                FeaturedCategoriesWidget(
                                  model: _model,
                                  updateCallback: () async { safeSetState(() {}); },
                                ),
                              ],
                              ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _searchController,
                                        decoration: InputDecoration(
                                          hintText: 'Buscar productos...',
                                          prefixIcon: const Icon(Icons.search),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(12.0),
                                          ),
                                          filled: true,
                                          fillColor: FlutterFlowTheme.of(context).secondaryBackground,
                                        ),
                                        onSubmitted: (value) {
                                          if (value.isNotEmpty) {
                                            context.pushNamed(
                                              'searchResults',
                                              queryParameters: {'q': value}.withoutNulls,
                                            );
                                          }
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8.0),
                                    IconButton(
                                      icon: Icon(
                                        Icons.qr_code_scanner,
                                        color: FlutterFlowTheme.of(context).secondaryText,
                                        size: 28,
                                      ),
                                      onPressed: () async {
                                        final code = await Navigator.push<String>(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) => const baul_pandora.BarcodeScannerModal(),
                                          ),
                                        );
                                        if (code != null && code.isNotEmpty) {
                                          final isUuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false).hasMatch(code);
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
                                          if (products.isNotEmpty && context.mounted) {
                                            final slug = FFAppState().activeStoreSlug;
                                            if (slug.isNotEmpty) {
                                              context.pushNamed(
                                                StorefrontResolverPage.productRouteName,
                                                pathParameters: {
                                                  'slug': slug,
                                                  'productId': products.first.id,
                                                },
                                              );
                                            } else {
                                              context.pushNamed(
                                                ProductDetailsWidget.routeName,
                                                queryParameters: {
                                                  'productRef': serializeParam(
                                                    products.first,
                                                    ParamType.SupabaseRow,
                                                  ),
                                                }.withoutNulls,
                                              );
                                            }
                                          } else if (context.mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Producto no encontrado')));
                                          }
                                        }
                                      },
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        Icons.image_search,
                                        color: FlutterFlowTheme.of(context).secondaryText,
                                        size: 28,
                                      ),
                                      onPressed: () async {
                                        final picker = ImagePicker();
                                        final xfile = await picker.pickImage(source: ImageSource.gallery);
                                        if (xfile != null) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(content: Text('Analizando imagen para buscar...')),
                                          );
                                          try {
                                            final bytes = await xfile.readAsBytes();
                                            final keyword = await AIProductService.instance.identifyProductForSearch(bytes);
                                            if (keyword != null && keyword.isNotEmpty) {
                                              _searchController.text = keyword;
                                              if (context.mounted) {
                                                context.pushNamed(
                                                  'searchResults',
                                                  queryParameters: {'q': keyword}.withoutNulls,
                                                );
                                              }
                                            } else {
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  const SnackBar(content: Text('No se pudo identificar el producto en la imagen')),
                                                );
                                              }
                                            }
                                          } catch (e) {
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text('Error de IA: ${e.toString().replaceAll('Exception:', '')}')),
                                              );
                                            }
                                          }
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),

                        Expanded(
                          child: ProductListArea(
                            model: _model,
                          ),
                        ),
                        const StoreAdBanner(),
                        const LegalLinksFooter(compact: true),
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

  Widget _buildStoreHeroBanner(BuildContext context) {
    return ListenableBuilder(
      listenable: StoreThemeService.instance,
      builder: (context, _) {
        final store = StoreThemeService.instance.currentStore;
        if (store == null || !store.mostrarBanner) {
          return const SizedBox.shrink();
        }
        final hasBannerImg =
            store.bannerUrl != null && store.bannerUrl!.trim().isNotEmpty;
        final hasText = store.tituloBanner.isNotEmpty ||
            store.subtituloBanner.isNotEmpty;
        if (!hasBannerImg && !hasText) {
          return const SizedBox.shrink();
        }

        final primaryColor = FlutterFlowTheme.of(context).primary;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16.0, 6.0, 0.0, 8.0),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14.0),
            child: SizedBox(
              width: double.infinity,
              height: hasBannerImg ? 140.0 : null,
              child: Stack(
                fit: hasBannerImg ? StackFit.expand : StackFit.loose,
                children: [
                  if (hasBannerImg)
                    BottekiaNetworkImage(
                      imageUrl: store.bannerUrl,
                      fit: BoxFit.cover,
                      memCacheWidth: 1200,
                    ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18.0, vertical: 14.0),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: hasBannerImg
                            ? [
                                Colors.black.withValues(alpha: 0.7),
                                Colors.black.withValues(alpha: 0.2),
                              ]
                            : [
                                primaryColor.withValues(alpha: 0.16),
                                primaryColor.withValues(alpha: 0.05),
                              ],
                        begin: Alignment.bottomLeft,
                        end: Alignment.topRight,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (store.tituloBanner.isNotEmpty)
                          Text(
                            store.tituloBanner,
                            style: TextStyle(
                              fontSize: 18.0,
                              fontWeight: FontWeight.bold,
                              color: hasBannerImg
                                  ? Colors.white
                                  : FlutterFlowTheme.of(context).primaryText,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        if (store.subtituloBanner.isNotEmpty) ...[
                          const SizedBox(height: 4.0),
                          Text(
                            store.subtituloBanner,
                            style: TextStyle(
                              fontSize: 13.0,
                              color: hasBannerImg
                                  ? Colors.white.withValues(alpha: 0.9)
                                  : FlutterFlowTheme.of(context).secondaryText,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

