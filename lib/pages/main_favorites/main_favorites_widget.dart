import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/components/product_card/bottekia_product_card.dart';
import 'package:baul_pandora/components/top_nav/top_nav_widget.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/pages/main_home_page/components/product_list_area.dart';
import 'package:baul_pandora/pages/main_home_page/main_home_page_widget.dart';
import 'package:baul_pandora/services/discount_service.dart';
import 'package:baul_pandora/services/exchange_rate_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

import 'main_favorites_model.dart';
export 'main_favorites_model.dart';

/// Página de Favoritos modernizada con `BottekiaProductCard`, grid responsivo
/// 2–4 columnas, doble moneda USD + BCV y estado vacío con CTA al catálogo.
class MainFavoritesWidget extends StatefulWidget {
  const MainFavoritesWidget({super.key});

  static String routeName = 'mainFavorites';
  static String routePath = '/mainFavorites';

  @override
  State<MainFavoritesWidget> createState() => _MainFavoritesWidgetState();
}

class _MainFavoritesWidgetState extends State<MainFavoritesWidget> {
  late MainFavoritesModel _model;
  double _effectiveRate = 0.0;
  List<DiscountRule> _activeDiscounts = [];

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => MainFavoritesModel());
    _loadMeta();
  }

  Future<void> _loadMeta() async {
    final store = StoreThemeService.instance.currentStore;
    final storeId = store?.id ?? FFAppState().activeStoreId;
    final rate =
        await ExchangeRateService.instance.getEffectiveRateForStore(store);
    final rules = storeId.isNotEmpty
        ? await DiscountService.instance.getActiveRulesForStore(storeId)
        : <DiscountRule>[];
    if (!mounted) return;
    setState(() {
      _effectiveRate = rate;
      _activeDiscounts = rules;
    });
  }

  Future<List<ProductosRow>> _fetchFavoriteProducts(
    List<String> favoriteIds,
    String activeStoreId,
  ) async {
    if (favoriteIds.isEmpty) return [];
    try {
      var query = SupaFlow.client
          .from('productos')
          .select(kCatalogCardColumns)
          .inFilter('id', favoriteIds)
          .eq('activo', true);
      if (activeStoreId.isNotEmpty) {
        query = query.eq('tienda_id', activeStoreId);
      }
      final res = await query;
      final byId = {
        for (final item in (res as List))
          item['id'].toString():
              ProductosRow(Map<String, dynamic>.from(item as Map)),
      };
      return favoriteIds
          .where((id) => byId.containsKey(id))
          .map((id) => byId[id]!)
          .toList();
    } catch (e) {
      debugPrint('Error cargando favoritos: $e');
      return [];
    }
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<FFAppState>();
    final theme = FlutterFlowTheme.of(context);
    final favoriteIds = appState.itemsFavoritos.toList();
    final screenWidth = MediaQuery.sizeOf(context).width;

    return Scaffold(
      backgroundColor: theme.primaryBackground,
      body: SafeArea(
        child: Column(
          children: [
            wrapWithModel(
              model: _model.topNavModel,
              updateCallback: () => safeSetState(() {}),
              child: const TopNavWidget(),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1280),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                        child: Row(
                          children: [
                            Text(
                              'Mis Favoritos',
                              style: GoogleFonts.interTight(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: theme.primaryText,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: theme.secondaryBackground,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: theme.alternate),
                              ),
                              child: Text(
                                '${favoriteIds.length}',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: theme.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: favoriteIds.isEmpty
                            ? _buildEmptyFavorites(theme)
                            : FutureBuilder<List<ProductosRow>>(
                                future: _fetchFavoriteProducts(
                                  favoriteIds,
                                  appState.activeStoreId,
                                ),
                                builder: (context, snapshot) {
                                  if (!snapshot.hasData) {
                                    return Center(
                                      child: CircularProgressIndicator(
                                        color: theme.primary,
                                      ),
                                    );
                                  }
                                  final products = snapshot.data!;
                                  if (products.isEmpty) {
                                    return _buildEmptyFavorites(theme);
                                  }
                                  final cols = screenWidth >= 1120
                                      ? 4
                                      : (screenWidth >= 760 ? 3 : 2);
                                  return GridView.builder(
                                    padding: const EdgeInsets.all(16),
                                    itemCount: products.length,
                                    gridDelegate:
                                        SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: cols,
                                      crossAxisSpacing: 12,
                                      mainAxisSpacing: 12,
                                      childAspectRatio:
                                          screenWidth < 460 ? 0.56 : 0.68,
                                    ),
                                    itemBuilder: (context, idx) =>
                                        BottekiaProductCard(
                                      product: products[idx],
                                      mode: BottekiaCardMode.classicGrid,
                                      activeDiscounts: _activeDiscounts,
                                      effectiveRate: _effectiveRate,
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyFavorites(FlutterFlowTheme theme) {
    return Center(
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
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: theme.storeContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.favorite_border_rounded,
                    size: 30, color: theme.primary),
              ),
              const SizedBox(height: 14),
              Text(
                'Aún no tienes favoritos guardados',
                textAlign: TextAlign.center,
                style: GoogleFonts.interTight(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: theme.primaryText,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Toca el corazón en cualquier producto para guardarlo o recibir aviso si vuelve a tener stock.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  color: theme.secondaryText,
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: () =>
                    context.goNamed(MainHomePageWidget.routeName),
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.primary,
                  foregroundColor: theme.onPrimary,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Explorar catálogo'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
