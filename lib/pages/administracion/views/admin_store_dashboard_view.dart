import 'package:flutter/material.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';
import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/pages/administracion/components/bulk_product_import_modal.dart';
import 'package:baul_pandora/components/cached_product_image.dart';
import 'package:baul_pandora/components/store_selector_modal.dart';
import 'package:baul_pandora/components/store_share_dialog.dart';
import 'admin_subscription_view.dart';
import 'admin_custom_domain_view.dart';
import 'admin_store_settings_view.dart';
import 'admin_team_view.dart';

class AdminStoreDashboardView extends StatefulWidget {
  const AdminStoreDashboardView({super.key});

  @override
  State<AdminStoreDashboardView> createState() => _AdminStoreDashboardViewState();
}

class _AdminStoreDashboardViewState extends State<AdminStoreDashboardView> {
  bool _isLoading = true;
  StoreData? _store;
  double _totalSales = 0.0;
  int _pendingOrdersCount = 0;
  int _productsCount = 0;

  @override
  void initState() {
    super.initState();
    _loadStoreData();
  }

  Future<void> _loadStoreData() async {
    setState(() => _isLoading = true);
    try {
      final store = await StoreService.instance.getMyStore();
      _store = store;

      if (store != null) {
        StoreThemeService.instance.setStore(store);
        await _fetchStoreMetrics(store.id);
      }
    } catch (e) {
      debugPrint('Error cargando panel de tienda: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchStoreMetrics(String storeId) async {
    try {
      final rpcRes = await SupaFlow.client.rpc(
        'get_store_kpis',
        params: {'p_tienda_id': storeId},
      );
      if (rpcRes is Map) {
        final kpis = Map<String, dynamic>.from(rpcRes);
        if (!mounted) return;
        setState(() {
          _productsCount = (kpis['total_productos'] as num?)?.toInt() ?? 0;
          _pendingOrdersCount = (kpis['pedidos_pendientes'] as num?)?.toInt() ?? 0;
          _totalSales = (kpis['ventas_totales_usd'] as num?)?.toDouble() ?? 0.0;
        });
        return;
      }
    } catch (e) {
      debugPrint('Aviso: RPC get_store_kpis no disponible, usando fallback ligero: $e');
    }

    try {
      final productsRes = await SupaFlow.client
          .from('productos')
          .select('id')
          .eq('tienda_id', storeId)
          .eq('activo', true)
          .eq('es_variacion', false)
          .count();
      final pCount = productsRes.count;

      final ordersRes = await SupaFlow.client
          .from('pedidos')
          .select('total_price, status')
          .eq('tienda_id', storeId)
          .limit(500);

      double salesSum = 0;
      int pendingCount = 0;
      for (var order in (ordersRes as List)) {
        final price = (order['total_price'] as num?)?.toDouble() ?? 0.0;
        final status = (order['status'] ?? '').toString();
        if (status == 'completado' || status == 'confirmado' || status == 'pagado' || status == 'despachado') {
          salesSum += price;
        }
        if (status == 'pendiente' || status == 'apartado' || status == 'pendiente_pago' || status == 'por_verificar') {
          pendingCount++;
        }
      }

      if (!mounted) return;
      setState(() {
        _productsCount = pCount;
        _totalSales = salesSum;
        _pendingOrdersCount = pendingCount;
      });
    } catch (e) {
      debugPrint('Nota: Métricas multi-tenant cargadas o sin registros previos: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_store == null) {
      return _buildNoStoreView(theme);
    }

    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cabecera con Branding de la Tienda
            _buildStoreHeader(theme),
            const SizedBox(height: 24),

            // Métricas y KPIs de la Tienda
            Text('Métricas de la Tienda', style: theme.titleLarge.override(fontFamily: 'Inter', fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            _buildMetricsGrid(theme),
            const SizedBox(height: 32),

            // Acciones Rápidas del Comerciante
            Text('Gestión y Herramientas', style: theme.titleLarge.override(fontFamily: 'Inter', fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            _buildQuickActionsGrid(theme),
          ],
        ),
      ),
    );
  }

  // --- Vista cuando el usuario no ha registrado ninguna tienda ---
  Widget _buildNoStoreView(FlutterFlowTheme theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: theme.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.storefront_rounded, size: 72, color: theme.primary),
            ),
            const SizedBox(height: 24),
            Text(
              '¡Aún no tienes una tienda registrada!',
              style: theme.headlineSmall.override(fontFamily: 'Inter', fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              'Comienza en menos de 2 minutos subiendo tu logo, eligiendo tus colores y creando tu catálogo independiente.',
              style: theme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: () {
                context.pushNamed('storeRegister');
              },
              icon: const Icon(Icons.add_business_rounded),
              label: const Text('Registrar Mi Tienda Ahora'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                backgroundColor: theme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Cabecera de la Tienda ---
  Widget _buildStoreHeader(FlutterFlowTheme theme) {
    final primaryColor = StoreThemeService.instance.primaryColor;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.alternate),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          // Logo de la Tienda
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: primaryColor.withValues(alpha: 0.3)),
            ),
            child: _store!.logoUrl != null && _store!.logoUrl!.isNotEmpty
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: BottekiaNetworkImage(
                      imageUrl: _store!.logoUrl,
                      fit: BoxFit.cover,
                      memCacheWidth: 200,
                      fallbackIcon: Icons.storefront_rounded,
                    ),
                  )
                : Icon(Icons.storefront_rounded, size: 36, color: primaryColor),
          ),
          const SizedBox(width: 16),

          // Información de la Tienda
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      _store!.nombre,
                      style: theme.headlineSmall.override(fontFamily: 'Inter', fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.green.shade100,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _store!.plan.toUpperCase(),
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                InkWell(
                  onTap: () => StoreShareDialog.show(context, _store!),
                  borderRadius: BorderRadius.circular(6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.link_rounded, size: 16, color: primaryColor),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          (_store!.dominioPersonalizado != null &&
                                  _store!.dominioPersonalizado!.isNotEmpty &&
                                  (_store!.estadoDominio == 'conectado' ||
                                      _store!.estadoDominio == 'activo'))
                              ? _store!.dominioPersonalizado!
                              : 'bottekia.com/t/${_store!.slug}',
                          style: theme.bodySmall.override(
                            color: primaryColor,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.qr_code_2_rounded, size: 16, color: primaryColor),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Botones de Compartir QR, Cambiar Tienda y Nueva Tienda
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => StoreShareDialog.show(context, _store!),
                icon: const Icon(Icons.qr_code_rounded, size: 18),
                label: const Text('Compartir / QR'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  StoreSelectorModal.show(
                    context,
                    onStoreSelected: (selectedStore) {
                      _loadStoreData();
                    },
                  );
                },
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('Cambiar Tienda'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              ElevatedButton.icon(
                onPressed: () async {
                  final eligibility = await StoreService.instance.checkStoreCreationEligibility();
                  if (!eligibility.canCreate) {
                    if (mounted) {
                      showDialog(
                        context: context,
                        builder: (dialogCtx) => AlertDialog(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          title: const Row(
                            children: [
                              Icon(Icons.stars_rounded, color: Colors.purple, size: 28),
                              SizedBox(width: 8),
                              Text('Límite de Tiendas'),
                            ],
                          ),
                          content: Text(
                            eligibility.message ?? 'Actualiza a Plan Pro para gestionar múltiples tiendas.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(dialogCtx).pop(),
                              child: const Text('Cerrar'),
                            ),
                            ElevatedButton(
                              onPressed: () {
                                Navigator.of(dialogCtx).pop();
                                _openResponsiveModal(const AdminSubscriptionView());
                              },
                              style: ElevatedButton.styleFrom(backgroundColor: Colors.purple, foregroundColor: Colors.white),
                              child: const Text('Ver Plan Pro'),
                            ),
                          ],
                        ),
                      );
                    }
                    return;
                  }
                  if (context.mounted) {
                    context.pushNamed('storeRegister');
                  }
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Nueva'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openResponsiveModal(Widget child, {double maxWidth = 920}) async {
    final screenSize = MediaQuery.sizeOf(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: maxWidth,
            maxHeight: screenSize.height * 0.88,
          ),
          child: Container(
            width: double.infinity,
            height: screenSize.height * 0.85,
            decoration: BoxDecoration(
              color: FlutterFlowTheme.of(context).primaryBackground,
              borderRadius: BorderRadius.circular(20),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(
                children: [
                  child,
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Material(
                      color: FlutterFlowTheme.of(context)
                          .secondaryBackground
                          .withValues(alpha: 0.9),
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: 'Cerrar',
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.of(dialogContext).pop(),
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
    if (mounted) {
      _loadStoreData();
    }
  }

  // --- Grid de Métricas ---
  Widget _buildMetricsGrid(FlutterFlowTheme theme) {
    return LayoutBuilder(
      builder: (context, constraints) {
        int crossAxisCount = constraints.maxWidth > 800 ? 4 : 2;
        double spacing = 16;
        double cardWidth = (constraints.maxWidth - (spacing * (crossAxisCount - 1))) / crossAxisCount;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            _buildKpiCard('Ventas de la Tienda', '\$${_totalSales.toStringAsFixed(2)}', Icons.monetization_on_rounded, Colors.green, cardWidth, theme),
            _buildKpiCard('Pedidos Pendientes', '$_pendingOrdersCount', Icons.pending_actions_rounded, Colors.orange, cardWidth, theme),
            _buildKpiCard('Catálogo de Productos', '$_productsCount', Icons.inventory_2_rounded, Colors.teal, cardWidth, theme),
            _buildKpiCard('Plan de la Tienda', _store!.plan.toUpperCase(), Icons.stars_rounded, Colors.purple, cardWidth, theme),
          ],
        );
      },
    );
  }

  Widget _buildKpiCard(String title, String value, IconData icon, Color color, double width, FlutterFlowTheme theme) {
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.secondaryBackground,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: theme.alternate),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 12),
            Text(title, style: theme.bodySmall),
            const SizedBox(height: 4),
            Text(value, style: theme.titleLarge.override(fontFamily: 'Inter', fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  // --- Grid de Acciones del Comerciante ---
  Widget _buildQuickActionsGrid(FlutterFlowTheme theme) {
    final appState = AppStateNotifier.instance;
    final canProducts = appState.hasPermission('gestionar_productos');
    final canConfigure = appState.hasPermission('configurar_tienda');
    final canPaymentsConfig = appState.hasPermission('gestionar_pagos_config');
    final canTeam = appState.hasPermission('gestionar_equipo');

    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        if (canProducts)
          _buildActionButton(
            theme,
            title: 'Crear Producto',
            subtitle: 'Añade ítems a tu catálogo',
            icon: Icons.add_box_rounded,
            color: Colors.blue,
            onTap: () => context.pushNamed('productCreate'),
          ),
        if (canProducts)
          _buildActionButton(
            theme,
            title: 'Importar Catálogo',
            subtitle: 'Carga masiva CSV / Excel',
            icon: Icons.file_upload_outlined,
            color: const Color(0xFF0284C7),
            onTap: () async {
              await showDialog(
                context: context,
                builder: (dialogContext) => BulkProductImportModal(
                  onImportCompleted: () {
                    _loadStoreData();
                  },
                ),
              );
            },
          ),
        if (canConfigure)
          _buildActionButton(
            theme,
            title: 'Configuración & Portada',
            subtitle: 'Logo, banner, colores y diseño',
            icon: Icons.palette_rounded,
            color: Colors.purple,
            onTap: () => _openResponsiveModal(
              const AdminStoreSettingsView(initialTabIndex: 0),
            ),
          ),
        if (canPaymentsConfig)
          _buildActionButton(
            theme,
            title: 'Métodos de Pago',
            subtitle: 'Pago Móvil, Zelle, Binance privados',
            icon: Icons.account_balance_wallet_rounded,
            color: const Color(0xFF16A34A),
            onTap: () => _openResponsiveModal(
              const AdminStoreSettingsView(initialTabIndex: 1),
            ),
          ),
        if (canTeam)
          _buildActionButton(
            theme,
            title: 'Equipo y Permisos',
            subtitle: 'Cajeros y admins (máx. 2 admins)',
            icon: Icons.groups_rounded,
            color: Colors.indigo,
            onTap: () => _openResponsiveModal(
              const AdminTeamView(),
              maxWidth: 880,
            ),
          ),
        if (canConfigure)
          _buildActionButton(
            theme,
            title: 'Permitir Invitados',
            subtitle: _store!.permiteInvitados ? 'Compras sin registro ON' : 'Compras sin registro OFF',
            icon: _store!.permiteInvitados ? Icons.person_add_rounded : Icons.person_off_rounded,
            color: _store!.permiteInvitados ? Colors.green : Colors.grey,
            onTap: () async {
              final newValue = !_store!.permiteInvitados;
              final success = await StoreService.instance.updateGuestSetting(_store!.id, newValue);
              if (success) {
                _loadStoreData();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(newValue ? '✅ Checkout para invitados ACTIVADO' : '🔒 Checkout para invitados DESACTIVADO')),
                  );
                }
              }
            },
          ),
        _buildActionButton(
          theme,
          title: 'Mi Plan & Suscripción',
          subtitle: 'Límites, cuota y Plan Pro',
          icon: Icons.stars_rounded,
          color: Colors.purple,
          onTap: () => _openResponsiveModal(const AdminSubscriptionView()),
        ),
        if (canConfigure)
          _buildActionButton(
            theme,
            title: 'Dominio Propio',
            subtitle: 'Conectar o solicitar www.mitienda.com',
            icon: Icons.language_rounded,
            color: Colors.teal,
            onTap: () => _openResponsiveModal(
              const AdminCustomDomainView(),
              maxWidth: 880,
            ),
          ),
        if (canConfigure)
          _buildActionButton(
            theme,
            title: 'Módulos & Extensiones',
            subtitle: 'Conectar WooCommerce / Shopify',
            icon: Icons.extension_rounded,
            color: Colors.orange,
            onTap: () => context.pushNamed('adminIntegraciones'),
          ),
      ],
    );
  }

  Widget _buildActionButton(
    FlutterFlowTheme theme, {
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: 260,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.secondaryBackground,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.alternate),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.bodyMedium.override(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: theme.bodySmall.override(fontSize: 11)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
