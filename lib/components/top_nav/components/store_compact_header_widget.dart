import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:baul_pandora/components/cached_product_image.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

class StoreCompactHeaderWidget extends StatelessWidget {
  const StoreCompactHeaderWidget({super.key});

  Future<void> _openWhatsApp(String phone, String storeName) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final uri = Uri.parse(
      'https://wa.me/$cleanPhone?text=${Uri.encodeComponent('¡Hola! Me gustaría hacer una consulta en la tienda $storeName')}',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: StoreThemeService.instance,
      builder: (context, _) {
        final store = StoreThemeService.instance.currentStore;
        if (store == null) return const SizedBox.shrink();

        final theme = FlutterFlowTheme.of(context);
        final primaryColor = theme.primary;
        final displayUrl = store.dominioPersonalizado != null &&
                (store.estadoDominio == 'activo' ||
                    store.estadoDominio == 'conectado')
            ? store.dominioPersonalizado!
            : 'bottekia.com/t/${store.slug}';

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 1280.0),
              padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 8.0),
              decoration: BoxDecoration(
                color: theme.secondaryBackground,
                borderRadius: BorderRadius.circular(12.0),
                border: Border.all(
                  color: theme.alternate,
                  width: 1.0,
                ),
              ),
              child: Row(
                children: [
                  if (store.logoUrl != null && store.logoUrl!.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8.0),
                      child: BottekiaNetworkImage(
                        imageUrl: store.logoUrl,
                        width: 34.0,
                        height: 34.0,
                        fit: BoxFit.cover,
                        memCacheWidth: 120,
                        errorWidget: (_, __, ___) => Icon(
                          Icons.storefront_rounded,
                          color: primaryColor,
                          size: 24.0,
                        ),
                      ),
                    )
                  else
                    Container(
                      width: 34.0,
                      height: 34.0,
                      decoration: BoxDecoration(
                        color: theme.storeContainer,
                        borderRadius: BorderRadius.circular(8.0),
                      ),
                      child: Icon(
                        Icons.storefront_rounded,
                        color: primaryColor,
                        size: 18.0,
                      ),
                    ),
                  const SizedBox(width: 10.0),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                store.nombre,
                                style: GoogleFonts.interTight(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15.0,
                                  color: theme.primaryText,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 4.0),
                            Icon(
                              Icons.verified_rounded,
                              color: primaryColor,
                              size: 16.0,
                            ),
                          ],
                        ),
                        Text(
                          displayUrl,
                          style: GoogleFonts.inter(
                            fontSize: 11.0,
                            color: theme.secondaryText,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (store.whatsappActivo &&
                      store.telefonoContacto != null &&
                      store.telefonoContacto!.trim().isNotEmpty)
                    InkWell(
                      onTap: () => _openWhatsApp(store.telefonoContacto!, store.nombre),
                      borderRadius: BorderRadius.circular(10.0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 7.0),
                        decoration: BoxDecoration(
                          color: theme.whatsappGreen,
                          borderRadius: BorderRadius.circular(10.0),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.chat_rounded,
                              color: Colors.white,
                              size: 15.0,
                            ),
                            const SizedBox(width: 6.0),
                            Text(
                              'WhatsApp',
                              style: GoogleFonts.inter(
                                fontSize: 12.0,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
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
