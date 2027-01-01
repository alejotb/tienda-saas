import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/components/store_selector_modal.dart';
import 'package:baul_pandora/components/store_share_dialog.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/pages/administracion/components/admin_order_details_modal.dart';
import 'package:baul_pandora/pages/administracion/components/bulk_product_import_modal.dart';
import 'package:baul_pandora/pages/product_create/product_create_widget.dart';
import 'package:baul_pandora/pages/store_register/store_register_widget.dart';
import 'package:baul_pandora/services/discount_service.dart';
import 'package:baul_pandora/services/exchange_rate_service.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

/// Centro de Control del Comerciante (Diseño Stitch Desktop & Móvil).
/// Muestra 4 KPIs 100% REALES desde Supabase (sin visitas falsas), lista en vivo de
/// pedidos recientes con botón "Verificar", tarjeta directa al Editor de Portada
/// Reordenable y accesos rápidos a Promociones y Catálogo.
class AdminStoreDashboardView extends StatefulWidget {
  const AdminStoreDashboardView({
    super.key,
    this.onNavigateSection,
  });

  /// Callback opcional cuando está montado dentro de `AdminShell` para saltar directo
  /// a una sección (`pagos`, `despachos`, `productos`, `promociones`, `portada`, `pagosBcv`, `equipo`, `dominio`, `integraciones`, `planes`).
  final ValueChanged<String>? onNavigateSection;

  @override
  State<AdminStoreDashboardView> createState() =>
      _AdminStoreDashboardViewState();
}

class _AdminStoreDashboardViewState extends State<AdminStoreDashboardView> {
  bool _isLoading = true;
  StoreData? _store;
  double _effectiveRate = 0.0;

  double _totalSales = 0.0;
  int _pendingOrdersCount = 0;
  int _activeApartadosCount = 0;
  double _apartadosReservedUsd = 0.0;
  int _productsCount = 0;
  int _activePromosCount = 0;
  List<PedidosRow> _recentOrders = [];

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    setState(() => _isLoading = true);
    try {
      final store = await StoreService.instance.getMyStore();
      _store = store;

      if (store != null) {
        StoreThemeService.instance.setStore(store);
        final rate =
            await ExchangeRateService.instance.getEffectiveRateForStore(store);
        _effectiveRate = rate;

        // 1) KPIs SQL rápidos
        try {
          final kpiRes = await SupaFlow.client.rpc(
            'get_store_kpis',
            params: {'p_tienda_id': store.id},
          );
          if (kpiRes is Map) {
            _productsCount = (kpiRes['products_count'] as num?)?.toInt() ?? 0;
            _pendingOrdersCount =
                (kpiRes['pending_orders_count'] as num?)?.toInt() ?? 0;
            _totalSales = (kpiRes['total_sales'] as num?)?.toDouble() ?? 0.0;
          }
        } catch (rpcErr) {
          debugPrint('Fallback KPIs: $rpcErr');
        }

        // 2) Pedidos recientes, apartados activos y promociones activas en paralelo
        final futures = await Future.wait<dynamic>([
          PedidosTable().queryRows(
            queryFn: (q) => q
                .eq('tienda_id', store.id)
                .neq('status', 'carrito')
                .order('created_at', ascending: false),
            limit: 6,
          ),
          (() async => await SupaFlow.client
              .from('pedidos')
              .select('id, total_price')
              .eq('tienda_id', store.id)
              .eq('status', 'apartado'))(),
          DiscountService.instance.getActiveRulesForStore(store.id),
        ]);

        _recentOrders = futures[0] as List<PedidosRow>;
        final apartadosRows = futures[1] as List;
        _activeApartadosCount = apartadosRows.length;
        _apartadosReservedUsd = apartadosRows.fold<double>(
          0.0,
          (sum, r) => sum + ((r['total_price'] as num?)?.toDouble() ?? 0.0),
        );
        final promos = futures[2] as List<DiscountRule>;
        _activePromosCount = promos.where((r) => r.isCurrentlyValid()).length;
      }
    } catch (e) {
      debugPrint('Error cargando dashboard: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _goSection(String key) {
    if (widget.onNavigateSection != null) {
      widget.onNavigateSection!(key);
      return;
    }
    switch (key) {
      case 'pagos':
        context.goNamed('adminPagos');
        break;
      case 'despachos':
        context.goNamed('adminDespachos');
        break;
      case 'productos':
        context.goNamed('adminInventario');
        break;
      case 'integraciones':
        context.pushNamed('adminIntegraciones');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);
    if (_isLoading) {
      return Center(child: CircularProgressIndicator(color: theme.primary));
    }

    if (_store == null) {
      return _buildNoStoreView(theme);
    }

    final store = _store!;
    final isDesktop = MediaQuery.sizeOf(context).width >= 1024;
    final canMetrics = AppStateNotifier.instance.hasPermission('ver_metricas');
    final canProducts =
        AppStateNotifier.instance.hasPermission('gestionar_productos');
    final canConfig =
        AppStateNotifier.instance.hasPermission('configurar_tienda');
    final canPayments =
        AppStateNotifier.instance.hasPermission('confirmar_pagos');
    final activeBlocks =
        store.seccionesPortada.where((s) => s.visible).length;

    return RefreshIndicator(
      color: theme.platformPrimary,
      onRefresh: _loadDashboardData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(isDesktop ? 24 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1) KPI Cards (4 métricas 100% reales)
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 900 ? 4 : 2;
                final spacing = 12.0;
                final cardWidth =
                    (constraints.maxWidth - spacing * (cols - 1)) / cols;
                final cards = <Widget>[
                  if (canMetrics)
                    _buildKpiCard(
                      theme: theme,
                      width: cardWidth,
                      title: 'Ventas confirmadas',
                      value: ExchangeRateService.formatUsd(_totalSales),
                      subtitle: _effectiveRate > 0
                          ? ExchangeRateService.formatVes(
                              _totalSales, _effectiveRate)
                          : 'Total acumulado',
                      subtitleColor: theme.success,
                      onTap: canPayments ? () => _goSection('pagos') : null,
                    ),
                  if (canPayments)
                    _buildKpiCard(
                      theme: theme,
                      width: cardWidth,
                      title: 'Pagos por verificar',
                      value: '$_pendingOrdersCount',
                      valueColor: _pendingOrdersCount > 0
                          ? theme.warning
                          : theme.primaryText,
                      subtitle: _pendingOrdersCount > 0
                          ? 'Pendientes de revisión'
                          : 'Todo al día',
                      onTap: () => _goSection('pagos'),
                    ),
                  _buildKpiCard(
                    theme: theme,
                    width: cardWidth,
                    title: 'Apartados activos',
                    value: '$_activeApartadosCount',
                    subtitle: _activeApartadosCount > 0
                        ? '${ExchangeRateService.formatUsd(_apartadosReservedUsd)} reservados'
                        : (store.permiteApartados
                            ? 'Sin apartados hoy'
                            : 'Módulo desactivado'),
                    onTap: canPayments ? () => _goSection('pagos') : null,
                  ),
                  _buildKpiCard(
                    theme: theme,
                    width: cardWidth,
                    title: 'Catálogo activo',
                    value: store.isPro
                        ? '$_productsCount'
                        : '$_productsCount / 100',
                    subtitle: store.isPro
                        ? 'Plan Pro · Ilimitado'
                        : 'Plan Gratis · ${100 - _productsCount.clamp(0, 100)} disp.',
                    onTap: canProducts ? () => _goSection('productos') : null,
                  ),
                ];

                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: cards,
                );
              },
            ),
            const SizedBox(height: 20),

            // 2) Cuerpo principal Stitch: Pedidos recientes (Izq) + Portada & Promos (Der)
            if (isDesktop)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 6,
                    child: _buildRecentOrdersCard(theme, canPayments),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    flex: 4,
                    child: Column(
                      children: [
                        if (canConfig)
                          _buildHomepageShortcutCard(theme, store, activeBlocks),
                        if (canConfig) const SizedBox(height: 16),
                        if (canProducts || canConfig)
                          _buildPromotionsShortcutCard(theme),
                        const SizedBox(height: 16),
                        _buildQuickActionsCard(
                            theme, store, canProducts, canConfig),
                      ],
                    ),
                  ),
                ],
              )
            else ...[
              _buildRecentOrdersCard(theme, canPayments),
              const SizedBox(height: 16),
              if (canConfig)
                _buildHomepageShortcutCard(theme, store, activeBlocks),
              if (canConfig) const SizedBox(height: 16),
              if (canProducts || canConfig) _buildPromotionsShortcutCard(theme),
              const SizedBox(height: 16),
              _buildQuickActionsCard(theme, store, canProducts, canConfig),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildKpiCard({
    required FlutterFlowTheme theme,
    required double width,
    required String title,
    required String value,
    required String subtitle,
    Color? valueColor,
    Color? subtitleColor,
    VoidCallback? onTap,
  }) {
    return SizedBox(
      width: width,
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
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: theme.secondaryText,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.interTight(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: valueColor ?? theme.primaryText,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: subtitleColor ?? theme.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRecentOrdersCard(FlutterFlowTheme theme, bool canPayments) {
    return Container(
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.alternate),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Pedidos recientes',
                  style: GoogleFonts.interTight(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: theme.primaryText,
                  ),
                ),
                if (canPayments)
                  TextButton(
                    onPressed: () => _goSection('pagos'),
                    child: Text(
                      'Ver todos',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: theme.platformPrimary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.alternate),
          if (_recentOrders.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: Text(
                  'Todavía no has recibido pedidos en esta tienda.',
                  style: GoogleFonts.inter(
                      fontSize: 13.5, color: theme.secondaryText),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _recentOrders.length,
              separatorBuilder: (_, __) =>
                  Divider(height: 1, color: theme.alternate),
              itemBuilder: (context, idx) {
                final order = _recentOrders[idx];
                final status = (order.status ?? 'pendiente').toLowerCase();
                final isPending = status == 'pendiente' ||
                    status == 'pendiente_pago' ||
                    status == 'apartado';
                final isConfirmed =
                    status == 'confirmado' || status == 'pagado';
                final shortId = order.pedidoNombre?.isNotEmpty == true
                    ? order.pedidoNombre!
                    : '#${order.id.substring(0, 8).toUpperCase()}';
                final client = order.nombreCliente?.isNotEmpty == true
                    ? order.nombreCliente!
                    : (order.emailCliente ?? 'Cliente');
                final dateStr = order.createdAt != null
                    ? DateFormat('dd/MM · HH:mm').format(order.createdAt!)
                    : '';

                return InkWell(
                  onTap: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => AdminOrderDetailsModal(pedidoId: order.id),
                    ).then((_) => _loadDashboardData());
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 13),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$shortId • $client',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: theme.primaryText,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                dateStr,
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  color: theme.secondaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          ExchangeRateService.formatUsd(order.totalPrice ?? 0),
                          style: GoogleFonts.interTight(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: theme.primaryText,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (isPending && canPayments)
                          ElevatedButton(
                            onPressed: () => _goSection('pagos'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: theme.platformPrimary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              minimumSize: Size.zero,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8)),
                            ),
                            child: const Text('Verificar',
                                style: TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w700)),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: isConfirmed
                                  ? theme.successContainer
                                  : theme.primaryBackground,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              status[0].toUpperCase() + status.substring(1),
                              style: GoogleFonts.inter(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: isConfirmed
                                    ? theme.onSuccessContainer
                                    : theme.secondaryText,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildHomepageShortcutCard(
    FlutterFlowTheme theme,
    StoreData store,
    int activeBlocks,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.alternate),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.view_agenda_outlined,
                  size: 20, color: theme.platformPrimary),
              const SizedBox(width: 8),
              Text(
                'Portada de tu tienda',
                style: GoogleFonts.interTight(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: theme.primaryText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Tienes $activeBlocks bloques activos en modo ${store.layoutPortada}. Reordena las secciones o ajusta la densidad del catálogo.',
            style: GoogleFonts.inter(
              fontSize: 13,
              color: theme.secondaryText,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => _goSection('portada'),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    theme.platformPrimary.withValues(alpha: 0.12),
                foregroundColor: theme.platformPrimary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Abrir Editor de Portada',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPromotionsShortcutCard(FlutterFlowTheme theme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.alternate),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.local_offer_outlined, size: 20, color: theme.error),
              const SizedBox(width: 8),
              Text(
                'Promociones y Descuentos',
                style: GoogleFonts.interTight(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: theme.primaryText,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.successContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$_activePromosCount activas',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: theme.onSuccessContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Crea descuentos de temporada, 2x1, 3x2, cupones y beneficios VIP por categoría, producto o puntos.',
            style: GoogleFonts.inter(
              fontSize: 13,
              color: theme.secondaryText,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _goSection('promociones'),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('Gestionar Promociones',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              style: OutlinedButton.styleFrom(
                foregroundColor: theme.primaryText,
                side: BorderSide(color: theme.alternate),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsCard(
    FlutterFlowTheme theme,
    StoreData store,
    bool canProducts,
    bool canConfig,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.alternate),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Accesos rápidos',
            style: GoogleFonts.interTight(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: theme.primaryText,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canProducts)
                ActionChip(
                  avatar: Icon(Icons.add_box_outlined,
                      size: 16, color: theme.platformPrimary),
                  label: const Text('Crear Producto'),
                  onPressed: () =>
                      context.pushNamed(ProductCreateWidget.routeName),
                ),
              if (canProducts)
                ActionChip(
                  avatar: Icon(Icons.upload_file_outlined,
                      size: 16, color: theme.platformPrimary),
                  label: const Text('Importar CSV'),
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (_) => const BulkProductImportModal(),
                    ).then((_) => _loadDashboardData());
                  },
                ),
              ActionChip(
                avatar:
                    Icon(Icons.qr_code_2_rounded, size: 16, color: theme.primary),
                label: const Text('Compartir / QR'),
                onPressed: () => StoreShareDialog.show(context, store),
              ),
              ActionChip(
                avatar: Icon(Icons.swap_horiz_rounded,
                    size: 16, color: theme.primary),
                label: const Text('Cambiar Tienda'),
                onPressed: () {
                  StoreSelectorModal.show(
                    context,
                    onStoreSelected: (_) => _loadDashboardData(),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNoStoreView(FlutterFlowTheme theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: theme.secondaryBackground,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: theme.alternate),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.storefront_rounded,
                  size: 54, color: theme.platformPrimary),
              const SizedBox(height: 14),
              Text(
                '¡Aún no tienes una tienda registrada!',
                textAlign: TextAlign.center,
                style: GoogleFonts.interTight(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: theme.primaryText,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Crea tu tienda gratis en menos de 2 minutos y empieza a recibir pedidos.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                    fontSize: 13.5, color: theme.secondaryText),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () => context.goNamed(StoreRegisterWidget.routeName),
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.platformPrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Crear mi tienda gratis'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
