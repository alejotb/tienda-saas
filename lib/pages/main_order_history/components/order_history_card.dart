import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/pages/full_cart_view/full_cart_view_widget.dart';
import 'package:baul_pandora/services/cart_service.dart';
import 'package:baul_pandora/services/exchange_rate_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

/// Tarjeta de pedido de cliente estilo Stitch con:
/// - Tracker visual de 4 pasos (1. Recibido -> 2. Verificando -> 3. Despachado -> 4. Entregado)
/// - Monto USD + Bs. BCV formateado
/// - Botón "Enviar comprobante" por WhatsApp para pagos pendientes
/// - Botón funcional "Volver a comprar" que re-agrega los artículos al carrito
class OrderHistoryCard extends StatelessWidget {
  const OrderHistoryCard({
    super.key,
    required this.order,
    this.itemCount,
    this.onTap,
  });

  final PedidosRow order;
  final int? itemCount;
  final VoidCallback? onTap;

  int _progressStage(String status) {
    switch (status.toLowerCase()) {
      case 'pendiente':
      case 'pendiente_pago':
      case 'apartado':
        return 2; // 1. Recibido (ok), 2. Verificando (activo)
      case 'pagado':
      case 'confirmado':
        return 3; // 3. Despachando/Por enviar
      case 'enviado':
      case 'despachado':
        return 3;
      case 'entregado':
      case 'completado':
        return 4;
      default:
        return 1;
    }
  }

  ({String label, Color bg, Color fg}) _statusBadge(
    FlutterFlowTheme theme,
    String status,
  ) {
    switch (status.toLowerCase()) {
      case 'pendiente':
      case 'pendiente_pago':
        return (
          label: 'Verificando pago',
          bg: theme.warningContainer,
          fg: theme.onWarningContainer,
        );
      case 'apartado':
        return (
          label: 'Apartado activo',
          bg: theme.storeContainer,
          fg: theme.primary,
        );
      case 'pagado':
      case 'confirmado':
        return (
          label: 'Pago confirmado',
          bg: theme.successContainer,
          fg: theme.onSuccessContainer,
        );
      case 'enviado':
      case 'despachado':
        return (
          label: 'Despachado',
          bg: theme.storeContainer,
          fg: theme.primary,
        );
      case 'entregado':
      case 'completado':
        return (
          label: 'Entregado',
          bg: theme.successContainer,
          fg: theme.onSuccessContainer,
        );
      case 'rechazado':
      case 'cancelado':
      case 'expirado':
        return (
          label: status[0].toUpperCase() + status.substring(1),
          bg: theme.errorContainer,
          fg: theme.onErrorContainer,
        );
      default:
        return (
          label: status.isEmpty ? 'Pendiente' : status,
          bg: theme.primaryBackground,
          fg: theme.secondaryText,
        );
    }
  }

  Future<void> _sendProofViaWhatsApp(BuildContext context) async {
    final store = StoreThemeService.instance.currentStore;
    final phone =
        store?.telefonoContacto?.replaceAll(RegExp(r'[^0-9]'), '') ?? '';
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Esta tienda no tiene un WhatsApp de contacto configurado.'),
        ),
      );
      return;
    }
    final shortId = order.pedidoNombre ?? '#${order.id.substring(0, 8)}';
    final msg =
        '¡Hola! Adjunto el comprobante de mi pedido $shortId por ${ExchangeRateService.formatUsd(order.totalPrice ?? 0)}.';
    final uri = Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(msg)}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _reorderItems(BuildContext context) async {
    try {
      final rows = await SupaFlow.client
          .from('pedido_items')
          .select('product_id, quantity, price_at_purchase')
          .eq('pedido_id', order.id);
      final items = rows as List;
      if (items.isEmpty) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('No encontramos artículos en este pedido.')),
        );
        return;
      }
      int added = 0;
      for (final raw in items) {
        final pid = raw['product_id']?.toString() ?? '';
        final qty = (raw['quantity'] as num?)?.toInt() ?? 1;
        final price = (raw['price_at_purchase'] as num?)?.toDouble() ?? 0.0;
        if (pid.isEmpty) continue;
        for (int i = 0; i < qty; i++) {
          await CartService.instance.addItem(pid, price);
        }
        added++;
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Agregamos $added producto(s) de vuelta a tu carrito.'),
          backgroundColor: FlutterFlowTheme.of(context).success,
          action: SnackBarAction(
            label: 'Ir al carrito',
            textColor: Colors.white,
            onPressed: () => context.pushNamed(FullCartViewWidget.routeName),
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo repetir el pedido: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);
    final store = StoreThemeService.instance.currentStore;
    final status = (order.status ?? 'pendiente').toLowerCase();
    final badge = _statusBadge(theme, status);
    final stage = _progressStage(status);
    final isCancelled =
        status == 'rechazado' || status == 'cancelado' || status == 'expirado';
    final isPending =
        status == 'pendiente' || status == 'pendiente_pago' || status == 'apartado';
    final isDone = status == 'entregado' || status == 'completado';
    final totalUsd = order.totalPrice ?? 0.0;
    final rate = ExchangeRateService.resolveEffectiveRateSync(
      store: store,
      bcvRate: ExchangeRateService.instance.cachedBcvRate,
    );
    final showVes = (store?.mostrarDobleMoneda ?? true) && rate > 0;
    final orderTitle = order.pedidoNombre?.isNotEmpty == true
        ? order.pedidoNombre!
        : 'Pedido #${order.id.substring(0, 8).toUpperCase()}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.alternate),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Cabecera: Número + Badge + Fecha
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          orderTitle,
                          style: GoogleFonts.interTight(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: theme.primaryText,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: badge.bg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            badge.label,
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: badge.fg,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      dateTimeFormat('d MMM yyyy', order.createdAt, locale: 'es'),
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        color: theme.secondaryText,
                      ),
                    ),
                  ],
                ),

                // Tracker visual de 4 pasos (cuando no está cancelado/expirado)
                if (!isCancelled) ...[
                  const SizedBox(height: 12),
                  _buildFourStepTracker(theme, stage, isPending),
                ],

                const SizedBox(height: 12),
                Divider(height: 1, color: theme.alternate),
                const SizedBox(height: 12),

                // Pie: Cantidad de ítems + Total USD/Bs + Botón de acción contextual
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ExchangeRateService.formatUsd(totalUsd),
                            style: GoogleFonts.interTight(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: theme.primaryText,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          Text(
                            [
                              if (showVes)
                                ExchangeRateService.formatVes(totalUsd, rate),
                              if (itemCount != null) '$itemCount artículo(s)',
                            ].join(' • '),
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: theme.secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isPending && (store?.whatsappActivo ?? false))
                      ElevatedButton.icon(
                        onPressed: () => _sendProofViaWhatsApp(context),
                        icon: const Icon(Icons.chat_rounded, size: 15),
                        label: const Text('Comprobante',
                            style: TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w700)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: theme.whatsappGreen,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                        ),
                      )
                    else if (isDone)
                      OutlinedButton.icon(
                        onPressed: () => _reorderItems(context),
                        icon: const Icon(Icons.replay_rounded, size: 15),
                        label: const Text('Volver a comprar',
                            style: TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w600)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.primaryText,
                          side: BorderSide(color: theme.alternate),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                        ),
                      )
                    else
                      OutlinedButton(
                        onPressed: onTap,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.primary,
                          side: BorderSide(color: theme.alternate),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text('Ver detalle',
                            style: TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w600)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFourStepTracker(
    FlutterFlowTheme theme,
    int currentStage,
    bool isVerifying,
  ) {
    const steps = [
      (idx: 1, label: '1. Recibido', icon: Icons.check_circle_outline_rounded),
      (idx: 2, label: '2. Verificando', icon: Icons.hourglass_top_rounded),
      (idx: 3, label: '3. Despachado', icon: Icons.local_shipping_outlined),
      (idx: 4, label: '4. Entregado', icon: Icons.inventory_2_outlined),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 520;
        final visibleSteps = compact
            ? steps.where((s) => s.idx <= currentStage.clamp(2, 4)).take(2).toList()
            : steps;

        return Row(
          children: visibleSteps.map((s) {
            final isDone = s.idx < currentStage || currentStage == 4;
            final isCurrent = s.idx == currentStage && currentStage < 4;
            final Color borderColor;
            final Color bgColor;
            final Color textColor;
            if (isDone) {
              borderColor = theme.primary.withValues(alpha: 0.45);
              bgColor = theme.storeContainer;
              textColor = theme.primary;
            } else if (isCurrent && isVerifying) {
              borderColor = theme.warning.withValues(alpha: 0.6);
              bgColor = theme.warningContainer;
              textColor = theme.onWarningContainer;
            } else if (isCurrent) {
              borderColor = theme.primary;
              bgColor = theme.storeContainer;
              textColor = theme.primary;
            } else {
              borderColor = theme.alternate;
              bgColor = theme.primaryBackground;
              textColor = theme.secondaryText;
            }

            return Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isDone ? Icons.check_circle_rounded : s.icon,
                      size: 14,
                      color: textColor,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        s.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: isDone || isCurrent
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: textColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
