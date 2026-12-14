import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/pages/legal/legal_document_page.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class LegalLinksFooter extends StatelessWidget {
  const LegalLinksFooter({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: 16.0,
        vertical: compact ? 10.0 : 14.0,
      ),
      decoration: BoxDecoration(
        color: theme.secondaryBackground.withValues(alpha: 0.7),
        border: Border(
          top: BorderSide(color: theme.alternate.withValues(alpha: 0.6)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12.0,
            runSpacing: 6.0,
            children: [
              _buildLink(
                context,
                label: 'Política de Privacidad',
                routeName: LegalDocumentPage.privacyRouteName,
              ),
              Text('•', style: TextStyle(color: theme.secondaryText, fontSize: 12)),
              _buildLink(
                context,
                label: 'Términos y Condiciones',
                routeName: LegalDocumentPage.termsRouteName,
              ),
              Text('•', style: TextStyle(color: theme.secondaryText, fontSize: 12)),
              _buildLink(
                context,
                label: 'Política de Seguridad',
                routeName: LegalDocumentPage.securityRouteName,
              ),
            ],
          ),
          if (!compact) ...[
            const SizedBox(height: 6.0),
            Text(
              '© 2026 Bottekia · Plataforma de tiendas en línea',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                color: theme.secondaryText,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLink(
    BuildContext context, {
    required String label,
    required String routeName,
  }) {
    final theme = FlutterFlowTheme.of(context);
    return InkWell(
      onTap: () => context.pushNamed(routeName),
      borderRadius: BorderRadius.circular(4.0),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: theme.primary,
            decoration: TextDecoration.underline,
            decorationColor: theme.primary.withValues(alpha: 0.5),
          ),
        ),
      ),
    );
  }
}
