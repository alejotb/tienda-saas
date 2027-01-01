import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_icon_button.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/dropdowns/order_summary_new/order_summary_new_widget.dart';
import 'package:badges/badges.dart' as badges;
import 'package:aligned_tooltip/aligned_tooltip.dart';
import 'package:aligned_dialog/aligned_dialog.dart';
import 'package:google_fonts/google_fonts.dart';

class CartBadgeWidget extends StatelessWidget {
  const CartBadgeWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<FFAppState>();
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(0.0, 0.0, 8.0, 0.0),
      child: badges.Badge(
        badgeContent: Text(
          valueOrDefault<String>(
            appState.itemsCarrito.length.toString(),
            '0',
          ),
          style: FlutterFlowTheme.of(context).labelSmall.override(
            fontFamily: 'Inter',
            color: FlutterFlowTheme.of(context).onPrimary,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.0,
          ),
        ),
        showBadge: appState.itemsCarrito.isNotEmpty,
        shape: badges.BadgeShape.circle,
        badgeColor: FlutterFlowTheme.of(context).primary,
        elevation: 2.0,
        padding: const EdgeInsets.all(6.0),
        position: badges.BadgePosition.topEnd(top: -4, end: -4),
        animationType: badges.BadgeAnimationType.scale,
        toAnimate: true,
        child: AlignedTooltip(
          content: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(8.0, 4.0, 8.0, 4.0),
            child: Text(
              'Mi Carrito',
              style: FlutterFlowTheme.of(context).labelMedium.override(
                fontFamily: 'Inter',
                letterSpacing: 0.0,
              ),
            ),
          ),
          offset: 4.0,
          preferredDirection: AxisDirection.down,
          borderRadius: BorderRadius.circular(8.0),
          backgroundColor: FlutterFlowTheme.of(context).secondaryBackground,
          elevation: 3.0,
          tailBaseWidth: 16.0,
          tailLength: 8.0,
          waitDuration: const Duration(milliseconds: 300),
          showDuration: const Duration(milliseconds: 600),
          child: Builder(
            builder: (context) => FlutterFlowIconButton(
              borderColor: FlutterFlowTheme.of(context).alternate,
              borderRadius: 12.0,
              borderWidth: 1.0,
              buttonSize: 42.0,
              fillColor: FlutterFlowTheme.of(context).secondaryBackground,
              icon: Icon(
                Icons.shopping_bag_outlined,
                color: FlutterFlowTheme.of(context).primaryText,
                size: 20.0,
              ),
              onPressed: () async {
                showAlignedDialog(
                  barrierColor: FlutterFlowTheme.of(context).accent4,
                  context: context,
                  isGlobal: false,
                  avoidOverflow: true,
                  targetAnchor: const AlignmentDirectional(1.0, 1.2)
                      .resolve(Directionality.of(context)),
                  followerAnchor: const AlignmentDirectional(1.0, -1.0)
                      .resolve(Directionality.of(context)),
                  builder: (dialogContext) {
                    return const Material(
                      color: Colors.transparent,
                      child: OrderSummaryNewWidget(),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
