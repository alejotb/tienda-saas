import 'package:flutter/material.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/pages/store_register/store_register_widget.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

/// Bloque discreto de monetización / marca para tiendas en Plan Free.
/// Reglas de producto:
/// - SOLO se muestra en el catálogo/portada de tiendas Plan Free (`shouldShowAds == true`).
/// - NUNCA se muestra en Plan Pro ni dentro de carrito/checkout/pagos.
class StoreAdBanner extends StatelessWidget {
  const StoreAdBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: StoreThemeService.instance,
      builder: (context, _) {
        final store = StoreThemeService.instance.currentStore;
        if (store == null || !store.shouldShowAds) {
          return const SizedBox.shrink();
        }

        final theme = FlutterFlowTheme.of(context);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
            decoration: BoxDecoration(
              color: theme.secondaryBackground,
              borderRadius: BorderRadius.circular(12.0),
              border: Border.all(color: theme.alternate),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: theme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'BOTTEKIA',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: theme.primary,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Tienda creada gratis con Bottekia • Lanza tu propio catálogo online',
                        style: theme.bodySmall.override(
                          color: theme.secondaryText,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                TextButton.icon(
                  onPressed: () {
                    context.pushNamed(StoreRegisterWidget.routeName);
                  },
                  icon: Icon(Icons.storefront_rounded,
                      size: 16, color: theme.primary),
                  label: Text(
                    'Crear mi tienda gratis',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: theme.primary,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
