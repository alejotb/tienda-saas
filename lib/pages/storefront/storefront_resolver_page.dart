import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:baul_pandora/app_state.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/main.dart';
import 'package:baul_pandora/pages/product_details/product_details_widget.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

/// Resuelve rutas públicas `/t/:slug` y `/t/:slug/p/:productId` sin requerir inicio de sesión.
class StorefrontResolverPage extends StatefulWidget {
  const StorefrontResolverPage({
    super.key,
    required this.slug,
    this.productId,
  });

  final String slug;
  final String? productId;

  static const String storeRouteName = 'storeFront';
  static const String storeRoutePath = '/t/:slug';

  static const String productRouteName = 'storeProductDetails';
  static const String productRoutePath = '/t/:slug/p/:productId';

  @override
  State<StorefrontResolverPage> createState() => _StorefrontResolverPageState();
}

class _StorefrontResolverPageState extends State<StorefrontResolverPage> {
  bool _loading = true;
  StoreData? _store;
  ProductosRow? _product;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant StorefrontResolverPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slug != widget.slug || oldWidget.productId != widget.productId) {
      _resolve();
    }
  }

  Future<void> _resolve() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
      _product = null;
    });

    try {
      final cleanSlug = widget.slug.trim().toLowerCase();
      if (cleanSlug.isEmpty) {
        setState(() {
          _loading = false;
          _errorMessage = 'El enlace de la tienda no es válido.';
        });
        return;
      }

      StoreData? store = StoreThemeService.instance.currentStore;
      if (store == null || store.slug.toLowerCase() != cleanSlug) {
        store = await StoreService.instance.getStoreBySlug(cleanSlug);
      }

      if (store == null || !store.activa) {
        if (!mounted) return;
        setState(() {
          _store = null;
          _loading = false;
          _errorMessage = 'No encontramos una tienda activa con el enlace "/t/$cleanSlug".';
        });
        return;
      }

      // Establecer contexto activo de la tienda y su branding
      FFAppState().activeStoreId = store.id;
      FFAppState().activeStoreSlug = store.slug;
      StoreThemeService.instance.setStore(store);

      ProductosRow? resolvedProduct;
      if (widget.productId != null && widget.productId!.trim().isNotEmpty) {
        final rows = await ProductosTable().queryRows(
          queryFn: (q) => q
              .eq('id', widget.productId!.trim())
              .eq('tienda_id', store!.id)
              .eq('activo', true),
          limit: 1,
        );
        resolvedProduct = rows.firstOrNull;
        if (resolvedProduct == null) {
          if (!mounted) return;
          setState(() {
            _store = store;
            _product = null;
            _loading = false;
            _errorMessage = 'Este producto ya no está disponible en ${store!.nombre}.';
          });
          return;
        }
      }

      if (!mounted) return;
      setState(() {
        _store = store;
        _product = resolvedProduct;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = 'Ocurrió un problema cargando esta tienda. Intenta de nuevo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);

    if (_loading) {
      return Scaffold(
        backgroundColor: theme.primaryBackground,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: theme.primary),
              const SizedBox(height: 16),
              Text(
                'Cargando tienda...',
                style: GoogleFonts.inter(color: theme.secondaryText),
              ),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null || _store == null) {
      return Scaffold(
        backgroundColor: theme.primaryBackground,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: theme.secondaryBackground,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: theme.alternate),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _store == null
                          ? Icons.store_mall_directory_outlined
                          : Icons.inventory_2_outlined,
                      size: 56,
                      color: theme.secondaryText,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _store == null ? 'Tienda no encontrada' : 'Producto no disponible',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.interTight(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: theme.primaryText,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _errorMessage ?? 'Verifica el enlace e intenta nuevamente.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        color: theme.secondaryText,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (_store != null)
                      ElevatedButton.icon(
                        onPressed: () => context.goNamed(
                          StorefrontResolverPage.storeRouteName,
                          pathParameters: {'slug': _store!.slug},
                        ),
                        icon: const Icon(Icons.storefront_rounded, size: 18),
                        label: Text('Ver catálogo de ${_store!.nombre}'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      )
                    else
                      ElevatedButton.icon(
                        onPressed: () => context.go('/'),
                        icon: const Icon(Icons.home_rounded, size: 18),
                        label: const Text('Ir a Bottekia'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (_product != null) {
      return ProductDetailsWidget(
        key: ValueKey('prod-${_product!.id}'),
        productRef: _product,
      );
    }

    return NavBarPage(
      key: ValueKey('store-${_store!.id}'),
      initialPage: 'mainHomePage',
    );
  }
}
