import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:baul_pandora/components/whatsapp_order_modal.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/nav/nav.dart';
import 'package:baul_pandora/services/discount_service.dart';
import 'package:baul_pandora/services/exchange_rate_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';
import 'package:baul_pandora/services/whatsapp_order_service.dart';

class CartSummaryComponent extends StatefulWidget {
  const CartSummaryComponent({
    super.key,
    required this.items,
    required this.subtotal,
    required this.totalPagado,
    required this.total,
    required this.bcvRate,
    this.onApartar,
    this.onComprar,
    this.isApartarEnabled = false,
    this.isComprarEnabled = false,
    this.onApartadoCreado,
    this.initialCouponCode,
    this.onCouponChanged,
  });

  final List<Map<String, dynamic>> items;
  final double subtotal;
  final double totalPagado;
  final double total;
  final double bcvRate;
  final VoidCallback? onApartar;
  final VoidCallback? onComprar;
  final bool isApartarEnabled;
  final bool isComprarEnabled;
  final VoidCallback? onApartadoCreado;
  final String? initialCouponCode;
  final ValueChanged<String?>? onCouponChanged;

  @override
  State<CartSummaryComponent> createState() => _CartSummaryComponentState();
}

class _CartSummaryComponentState extends State<CartSummaryComponent> {
  final TextEditingController _couponCtrl = TextEditingController();
  List<DiscountRule> _activeRules = [];
  String _appliedCouponCode = '';
  String _loadedStoreId = '';

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCouponCode?.trim() ?? '';
    if (initial.isNotEmpty) {
      _appliedCouponCode = initial;
      _couponCtrl.text = initial;
    }
    _loadStoreRules();
  }

  Future<void> _loadStoreRules() async {
    final storeId = StoreThemeService.instance.currentStore?.id ?? '';
    if (storeId.isEmpty || storeId == _loadedStoreId) return;
    _loadedStoreId = storeId;
    final rules = await DiscountService.instance.getActiveRulesForStore(storeId);
    if (mounted) setState(() => _activeRules = rules);
  }

  @override
  void dispose() {
    _couponCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);
    final store = StoreThemeService.instance.currentStore;
    final userRow = AppStateNotifier.instance.currentUserRow;

    if (store != null && store.id != _loadedStoreId) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadStoreRules());
    }

    final bool canUseWhatsApp = store != null &&
        store.whatsappActivo &&
        WhatsAppOrderService.instance
            .hasValidWhatsAppPhone(store.telefonoContacto);
    final bool allowsApartados = store?.permiteApartados == true;
    final String shippingBanner =
        store?.reglasEnvio['mensaje_envio_gratis']?.toString().trim() ?? '';
    final double freeShipMin = store?.envioGratisMinimo ?? 0.0;
    final bool unlockedFreeShip =
        freeShipMin > 0 && widget.subtotal >= freeShipMin;

    // Evaluar descuentos automáticos + cupón
    final promoItems = widget.items
        .map((it) => CartPromoItem(
              productId: (it['id'] ?? '').toString(),
              unitPrice: (it['precio'] as num?)?.toDouble() ?? 0.0,
              quantity: (it['cantidad'] as num?)?.toInt() ?? 1,
              categoryIds: (it['categorias'] is List)
                  ? (it['categorias'] as List).map((e) => e.toString()).toList()
                  : const [],
            ))
        .toList();

    final discountSummary = DiscountService.evaluateCartDiscounts(
      items: promoItems,
      rules: _activeRules,
      couponCode: _appliedCouponCode,
      userId: userRow?.id,
      userLoyaltyPoints: userRow?.puntosLealtad ?? 0,
    );

    final double effectiveTotal = (widget.total - discountSummary.totalDiscountUsd)
        .clamp(0.0, double.infinity);

    final double effectiveRate = ExchangeRateService.resolveEffectiveRateSync(
      store: store,
      bcvRate: widget.bcvRate,
    );
    final bool showDual =
        (store?.mostrarDobleMoneda ?? true) && effectiveRate > 0;
    final int totalUnits = widget.items.fold<int>(
      0,
      (sum, it) => sum + ((it['cantidad'] as num?)?.toInt() ?? 1),
    );
    final double minApartadoUsd =
        totalUnits * (store?.apartadoReservaMinima ?? 2.0);

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 430.0),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(16.0),
        border: Border.all(color: theme.alternate),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Resumen del pedido',
              style: GoogleFonts.interTight(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: theme.primaryText,
              ),
            ),
            if (unlockedFreeShip || shippingBanner.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: theme.successContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(Icons.local_shipping_outlined,
                        size: 16, color: theme.onSuccessContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        unlockedFreeShip
                            ? '¡Tienes envío nacional gratis activado en tu pedido!'
                            : shippingBanner,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: theme.onSuccessContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),

            // Campo de Cupón Promocional
            if (widget.items.isNotEmpty && _activeRules.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _couponCtrl,
                      textCapitalization: TextCapitalization.characters,
                      style: GoogleFonts.inter(
                          fontSize: 13, color: theme.primaryText),
                      decoration: InputDecoration(
                        hintText: 'Código de cupón (opcional)',
                        hintStyle: GoogleFonts.inter(
                            fontSize: 12.5, color: theme.secondaryText),
                        filled: true,
                        fillColor: theme.primaryBackground,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: theme.alternate),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: theme.alternate),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 38,
                    child: OutlinedButton(
                      onPressed: () {
                        final code = _couponCtrl.text.trim().toUpperCase();
                        setState(() => _appliedCouponCode = code);
                        widget.onCouponChanged?.call(code.isEmpty ? null : code);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.primary,
                        side: BorderSide(color: theme.primary),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('Aplicar',
                          style: TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
              if (discountSummary.couponError != null) ...[
                const SizedBox(height: 6),
                Text(
                  discountSummary.couponError!,
                  style: GoogleFonts.inter(fontSize: 11.5, color: theme.error),
                ),
              ],
              const SizedBox(height: 14),
            ],

            if (widget.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    'Selecciona uno o más productos para continuar.',
                    style: GoogleFonts.inter(
                        fontSize: 13, color: theme.secondaryText),
                  ),
                ),
              )
            else ...[
              _buildRow(
                theme,
                'Productos seleccionados ($totalUnits)',
                ExchangeRateService.formatUsd(widget.subtotal),
              ),
              if (discountSummary.hasAnyDiscount) ...[
                const SizedBox(height: 6),
                _buildRow(
                  theme,
                  discountSummary.appliedPromoNames.isNotEmpty
                      ? 'Descuento (${discountSummary.appliedPromoNames.join(", ")})'
                      : 'Descuentos aplicados',
                  '-${ExchangeRateService.formatUsd(discountSummary.totalDiscountUsd)}',
                  valueColor: theme.success,
                ),
              ],
              if (widget.totalPagado > 0) ...[
                const SizedBox(height: 6),
                _buildRow(
                  theme,
                  'Saldo a favor de apartados',
                  '-${ExchangeRateService.formatUsd(widget.totalPagado)}',
                  valueColor: theme.success,
                ),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Divider(height: 1, color: theme.alternate),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total a pagar',
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: theme.primaryText,
                        ),
                      ),
                      if (showDual)
                        Text(
                          'Tasa ${store?.tasaModo == 'manual' ? 'Tienda' : 'BCV'} (${ExchangeRateService.formatRate(effectiveRate)})',
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            color: theme.secondaryText,
                          ),
                        ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        ExchangeRateService.formatUsd(effectiveTotal),
                        style: GoogleFonts.interTight(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: theme.primaryText,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (showDual)
                        Text(
                          ExchangeRateService.formatVes(
                              effectiveTotal, effectiveRate),
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: theme.secondaryText,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ],

            if (widget.onApartar != null ||
                widget.onComprar != null ||
                (canUseWhatsApp && widget.items.isNotEmpty)) ...[
              const SizedBox(height: 18),
              if (widget.onComprar != null)
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: widget.isComprarEnabled ? widget.onComprar : null,
                    icon: const Icon(Icons.lock_outline_rounded, size: 17),
                    label: const Text(
                      'Pagar en línea',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.primary,
                      foregroundColor: theme.onPrimary,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              if (canUseWhatsApp && widget.items.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.whatsappGreen,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    icon: const Icon(Icons.chat_rounded, size: 18),
                    label: const Text(
                      'Pedir por WhatsApp',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (dialogContext) => WhatsAppOrderModal(
                          items: widget.items,
                          subtotal: widget.subtotal,
                          total: effectiveTotal,
                          bcvRate: effectiveRate,
                          onOrderPlaced: widget.onApartadoCreado,
                        ),
                      );
                    },
                  ),
                ),
              ],
              if (allowsApartados && widget.onApartar != null) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton.icon(
                    onPressed: widget.isApartarEnabled ? widget.onApartar : null,
                    icon: const Icon(Icons.savings_outlined, size: 17),
                    label: Text(
                      totalUnits > 0
                          ? 'Apartar productos (${ExchangeRateService.formatUsd(minApartadoUsd)} mín.)'
                          : 'Apartar productos',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.primaryText,
                      side: BorderSide(color: theme.alternate),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRow(
    FlutterFlowTheme theme,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: theme.secondaryText,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: valueColor ?? theme.primaryText,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
