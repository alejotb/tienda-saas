import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/index.dart';

/// Encabezado limpio estilo Stitch para el Checkout con regreso al carrito y badge "Compra protegida".
class CheckoutBreadcrumbs extends StatelessWidget {
  const CheckoutBreadcrumbs({
    super.key,
    this.subPage,
    required this.subPageName,
  });

  final bool? subPage;
  final String subPageName;

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);
    final label = subPageName.trim().isNotEmpty && subPageName != 'Verificar'
        ? subPageName
        : 'Finalizar Compra';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          OutlinedButton.icon(
            onPressed: () {
              if (Navigator.canPop(context)) {
                context.safePop();
              } else {
                context.goNamed(MainHomePageWidget.routeName);
              }
            },
            icon: const Icon(Icons.arrow_back_rounded, size: 16),
            label: Text(
              subPage == true ? 'Volver al carrito' : 'Volver',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.primaryText,
              backgroundColor: theme.secondaryBackground,
              side: BorderSide(color: theme.alternate),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.interTight(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: theme.primaryText,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: theme.successContainer,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline_rounded,
                    size: 14, color: theme.onSuccessContainer),
                const SizedBox(width: 5),
                Text(
                  'Compra protegida',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: theme.onSuccessContainer,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
