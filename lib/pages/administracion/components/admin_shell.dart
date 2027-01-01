import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:baul_pandora/components/store_selector_modal.dart';
import 'package:baul_pandora/components/store_share_dialog.dart';
import 'package:baul_pandora/components/top_nav/components/notification_badge_widget.dart';
import 'package:baul_pandora/components/top_nav/components/user_profile_widget.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/main.dart' show MyApp;
import 'package:baul_pandora/pages/administracion/admin_despachos_page.dart';
import 'package:baul_pandora/pages/administracion/admin_pagos_page.dart';
import 'package:baul_pandora/pages/administracion/views/admin_audit_view.dart';
import 'package:baul_pandora/pages/administracion/views/admin_custom_domain_view.dart';
import 'package:baul_pandora/pages/administracion/views/admin_discounts_view.dart';
import 'package:baul_pandora/pages/administracion/views/admin_homepage_editor_view.dart';
import 'package:baul_pandora/pages/administracion/views/admin_integrations_view.dart';
import 'package:baul_pandora/pages/administracion/views/admin_products_view.dart';
import 'package:baul_pandora/pages/administracion/views/admin_store_dashboard_view.dart';
import 'package:baul_pandora/pages/administracion/views/admin_store_settings_view.dart';
import 'package:baul_pandora/pages/administracion/views/admin_subscription_view.dart';
import 'package:baul_pandora/pages/administracion/views/admin_team_view.dart';
import 'package:baul_pandora/pages/main_home_page/main_home_page_widget.dart';
import 'package:baul_pandora/services/exchange_rate_service.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

enum AdminSection {
  resumen,
  pagos,
  despachos,
  productos,
  promociones,
  portada,
  pagosBcv,
  marcaModulos,
  equipo,
  dominio,
  integraciones,
  planes,
  auditoria,
}

AdminSection adminSectionFromKey(String key) {
  switch (key) {
    case 'pagos':
      return AdminSection.pagos;
    case 'despachos':
      return AdminSection.despachos;
    case 'productos':
    case 'inventario':
      return AdminSection.productos;
    case 'promociones':
    case 'descuentos':
      return AdminSection.promociones;
    case 'portada':
      return AdminSection.portada;
    case 'pagosBcv':
      return AdminSection.pagosBcv;
    case 'marcaModulos':
    case 'configuracion':
      return AdminSection.marcaModulos;
    case 'equipo':
      return AdminSection.equipo;
    case 'dominio':
      return AdminSection.dominio;
    case 'integraciones':
      return AdminSection.integraciones;
    case 'planes':
    case 'suscripcion':
      return AdminSection.planes;
    case 'auditoria':
      return AdminSection.auditoria;
    case 'resumen':
    default:
      return AdminSection.resumen;
  }
}

class _AdminNavItem {
  const _AdminNavItem({
    required this.section,
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.group,
    this.badge,
  });

  final AdminSection section;
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final String group;
  final String? badge;
}

/// Shell unificado del Panel de Administración de Bottekia (Diseño Stitch):
/// - Desktop (>= 1024px): Sidebar izquierdo fijo (256px) + Top Bar limpia + Workspace.
/// - Móvil (< 1024px): Top Bar compacta + Bottom Nav filtrado por RBAC + Drawer completo.
class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    this.initialSection = AdminSection.resumen,
    this.floatingActionButton,
  });

  final AdminSection initialSection;
  final Widget? floatingActionButton;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late AdminSection _currentSection;
  int _storeGeneration = 0;

  @override
  void initState() {
    super.initState();
    _currentSection = widget.initialSection;
    _bootstrapStoreAndRate();
  }

  @override
  void didUpdateWidget(covariant AdminShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSection != widget.initialSection) {
      _currentSection = widget.initialSection;
    }
  }

  Future<void> _bootstrapStoreAndRate() async {
    try {
      await ExchangeRateService.instance.getBcvRate();
      if (StoreThemeService.instance.currentStore == null) {
        final store = await StoreService.instance.getMyStore();
        if (store != null) {
          StoreThemeService.instance.setStore(store);
          FFAppState().activeStoreId = store.id;
          FFAppState().activeStoreSlug = store.slug;
        }
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  List<_AdminNavItem> _visibleNavItems() {
    final app = AppStateNotifier.instance;
    final canPayments = app.hasPermission('confirmar_pagos');
    final canDispatch = app.hasPermission('gestionar_despachos');
    final canProducts = app.hasPermission('gestionar_productos');
    final canConfig = app.hasPermission('configurar_tienda');
    final canPaymentConfig =
        app.hasPermission('gestionar_pagos_config') || canConfig;
    final canTeam = app.hasPermission('gestionar_equipo');
    final isSuper = app.isSuperAdmin;

    return [
      const _AdminNavItem(
        section: AdminSection.resumen,
        label: 'Resumen',
        icon: Icons.dashboard_outlined,
        activeIcon: Icons.dashboard_rounded,
        group: 'OPERACIONES',
      ),
      if (canPayments)
        const _AdminNavItem(
          section: AdminSection.pagos,
          label: 'Pagos',
          icon: Icons.payments_outlined,
          activeIcon: Icons.payments_rounded,
          group: 'OPERACIONES',
        ),
      if (canDispatch)
        const _AdminNavItem(
          section: AdminSection.despachos,
          label: 'Despachos',
          icon: Icons.local_shipping_outlined,
          activeIcon: Icons.local_shipping_rounded,
          group: 'OPERACIONES',
        ),
      if (canProducts)
        const _AdminNavItem(
          section: AdminSection.productos,
          label: 'Productos',
          icon: Icons.inventory_2_outlined,
          activeIcon: Icons.inventory_2_rounded,
          group: 'OPERACIONES',
        ),
      if (canProducts || canConfig)
        const _AdminNavItem(
          section: AdminSection.promociones,
          label: 'Promociones',
          icon: Icons.local_offer_outlined,
          activeIcon: Icons.local_offer_rounded,
          group: 'OPERACIONES',
          badge: 'Nuevo',
        ),
      if (canConfig)
        const _AdminNavItem(
          section: AdminSection.portada,
          label: 'Editor de Portada',
          icon: Icons.view_agenda_outlined,
          activeIcon: Icons.view_agenda_rounded,
          group: 'TIENDA Y DISEÑO',
        ),
      if (canPaymentConfig)
        const _AdminNavItem(
          section: AdminSection.pagosBcv,
          label: 'Pagos y Tasa BCV',
          icon: Icons.currency_exchange_rounded,
          activeIcon: Icons.currency_exchange_rounded,
          group: 'TIENDA Y DISEÑO',
        ),
      if (canConfig)
        const _AdminNavItem(
          section: AdminSection.marcaModulos,
          label: 'Marca y Módulos',
          icon: Icons.tune_rounded,
          activeIcon: Icons.tune_rounded,
          group: 'TIENDA Y DISEÑO',
        ),
      if (canTeam || canConfig)
        const _AdminNavItem(
          section: AdminSection.equipo,
          label: 'Equipo y Permisos',
          icon: Icons.group_outlined,
          activeIcon: Icons.group_rounded,
          group: 'CRECIMIENTO',
        ),
      if (canConfig)
        const _AdminNavItem(
          section: AdminSection.dominio,
          label: 'Dominio Propio',
          icon: Icons.language_rounded,
          activeIcon: Icons.language_rounded,
          group: 'CRECIMIENTO',
        ),
      if (canConfig)
        const _AdminNavItem(
          section: AdminSection.integraciones,
          label: 'Integraciones',
          icon: Icons.extension_outlined,
          activeIcon: Icons.extension_rounded,
          group: 'CRECIMIENTO',
        ),
      if (canConfig || isSuper)
        const _AdminNavItem(
          section: AdminSection.planes,
          label: 'Plan y Suscripción',
          icon: Icons.workspace_premium_outlined,
          activeIcon: Icons.workspace_premium_rounded,
          group: 'CRECIMIENTO',
        ),
      if (canConfig || canProducts || isSuper)
        const _AdminNavItem(
          section: AdminSection.auditoria,
          label: 'Auditoría',
          icon: Icons.history_rounded,
          activeIcon: Icons.history_rounded,
          group: 'CRECIMIENTO',
        ),
    ];
  }

  String _sectionTitle(AdminSection section) {
    switch (section) {
      case AdminSection.resumen:
        return 'Panel de Control';
      case AdminSection.pagos:
        return 'Confirmación de Pagos';
      case AdminSection.despachos:
        return 'Pedidos a Despachar';
      case AdminSection.productos:
        return 'Catálogo e Inventario';
      case AdminSection.promociones:
        return 'Promociones y Descuentos';
      case AdminSection.portada:
        return 'Editor de Portada';
      case AdminSection.pagosBcv:
        return 'Pagos Privados y Tasa BCV';
      case AdminSection.marcaModulos:
        return 'Marca, Envío y Módulos';
      case AdminSection.equipo:
        return 'Equipo y Permisos';
      case AdminSection.dominio:
        return 'Dominio Propio';
      case AdminSection.integraciones:
        return 'Integraciones';
      case AdminSection.planes:
        return 'Plan y Suscripción';
      case AdminSection.auditoria:
        return 'Auditoría de Inventario';
    }
  }

  void _selectSection(AdminSection section) {
    if (_scaffoldKey.currentState?.isDrawerOpen == true) {
      Navigator.of(context).pop();
    }
    if (_currentSection != section) {
      setState(() => _currentSection = section);
    }
  }

  void _openPublicStore(StoreData? store) {
    if (store != null) {
      FFAppState().activeStoreId = store.id;
      FFAppState().activeStoreSlug = store.slug;
      StoreThemeService.instance.setStore(store);
    }
    context.goNamed(MainHomePageWidget.routeName);
  }

  void _openStoreSwitcher() {
    StoreSelectorModal.show(
      context,
      onStoreSelected: (newStore) {
        if (!mounted) return;
        setState(() {
          _storeGeneration++;
        });
      },
    );
  }

  Widget _buildActiveView(AdminSection section, StoreData? store) {
    final key = ValueKey('${store?.id ?? 'none'}_${_storeGeneration}_${section.name}');
    switch (section) {
      case AdminSection.resumen:
        return AdminStoreDashboardView(
          key: key,
          onNavigateSection: (sKey) => _selectSection(adminSectionFromKey(sKey)),
        );
      case AdminSection.pagos:
        return AdminPagosPage(key: key, embeddedInShell: true);
      case AdminSection.despachos:
        return AdminDespachosPage(key: key, embeddedInShell: true);
      case AdminSection.productos:
        return Padding(
          key: key,
          padding: const EdgeInsets.all(16),
          child: const AdminProductsView(),
        );
      case AdminSection.promociones:
        return AdminDiscountsView(key: key);
      case AdminSection.portada:
        return AdminHomepageEditorView(key: key);
      case AdminSection.pagosBcv:
        return AdminStoreSettingsView(key: key, initialTabIndex: 1);
      case AdminSection.marcaModulos:
        return AdminStoreSettingsView(key: key, initialTabIndex: 0);
      case AdminSection.equipo:
        return AdminTeamView(key: key);
      case AdminSection.dominio:
        return AdminCustomDomainView(key: key);
      case AdminSection.integraciones:
        return AdminIntegrationsView(key: key);
      case AdminSection.planes:
        return AdminSubscriptionView(key: key);
      case AdminSection.auditoria:
        return Padding(
          key: key,
          padding: const EdgeInsets.all(16),
          child: const AdminAuditView(),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        StoreThemeService.instance,
        AppStateNotifier.instance,
        ExchangeRateService.instance.bcvRateNotifier,
      ]),
      builder: (context, _) {
        final theme = FlutterFlowTheme.of(context);
        final store = StoreThemeService.instance.currentStore;
        final isDesktop = MediaQuery.sizeOf(context).width >= 1024;
        final navItems = _visibleNavItems();

        // Fallback seguro si el usuario no tiene permiso en la sección solicitada
        final effectiveSection = navItems.any((i) => i.section == _currentSection)
            ? _currentSection
            : AdminSection.resumen;

        final mobileTabs = _buildMobileQuickTabs(navItems);

        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: theme.primaryBackground,
          floatingActionButton: widget.floatingActionButton,
          drawer: isDesktop
              ? null
              : Drawer(
                  backgroundColor: theme.secondaryBackground,
                  child: SafeArea(
                    child: _buildSidebarContent(
                      theme: theme,
                      store: store,
                      navItems: navItems,
                      activeSection: effectiveSection,
                    ),
                  ),
                ),
          bottomNavigationBar: isDesktop
              ? null
              : _buildMobileBottomBar(theme, mobileTabs, effectiveSection),
          body: SafeArea(
            child: Row(
              children: [
                if (isDesktop)
                  Container(
                    width: 256,
                    decoration: BoxDecoration(
                      color: theme.secondaryBackground,
                      border: Border(
                        right: BorderSide(color: theme.alternate),
                      ),
                    ),
                    child: _buildSidebarContent(
                      theme: theme,
                      store: store,
                      navItems: navItems,
                      activeSection: effectiveSection,
                    ),
                  ),
                Expanded(
                  child: Column(
                    children: [
                      _buildTopBar(
                        theme: theme,
                        store: store,
                        isDesktop: isDesktop,
                        section: effectiveSection,
                      ),
                      Expanded(
                        child: _buildActiveView(effectiveSection, store),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSidebarContent({
    required FlutterFlowTheme theme,
    required StoreData? store,
    required List<_AdminNavItem> navItems,
    required AdminSection activeSection,
  }) {
    final groups = <String, List<_AdminNavItem>>{};
    for (final item in navItems) {
      groups.putIfAbsent(item.group, () => []).add(item);
    }

    return Column(
      children: [
        // 1) Marca Bottekia
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: theme.platformPrimary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.storefront_rounded,
                    color: Colors.white, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bottekia',
                      style: GoogleFonts.interTight(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: theme.primaryText,
                      ),
                    ),
                    Text(
                      'Panel Comercio',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: theme.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // 2) Tarjeta Store Switcher
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Material(
            color: theme.primaryBackground,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: _openStoreSwitcher,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.alternate),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: theme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          (store?.nombre.isNotEmpty == true
                                  ? store!.nombre[0]
                                  : 'T')
                              .toUpperCase(),
                          style: GoogleFonts.interTight(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: theme.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            store?.nombre ?? 'Seleccionar tienda',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: theme.primaryText,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            store?.isPro == true ? 'Plan Pro' : 'Plan Gratis',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: store?.isPro == true
                                  ? theme.platformPrimary
                                  : theme.secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.unfold_more_rounded,
                        size: 18, color: theme.secondaryText),
                  ],
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 8),

        // 3) Lista de navegación agrupada
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            children: [
              for (final entry in groups.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                  child: Text(
                    entry.key,
                    style: GoogleFonts.inter(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                      color: theme.secondaryText,
                    ),
                  ),
                ),
                for (final item in entry.value)
                  _buildSidebarTile(
                    theme: theme,
                    item: item,
                    selected: item.section == activeSection,
                  ),
              ],
            ],
          ),
        ),

        // 4) Acciones inferiores fijas: Ver tienda pública + Pasar a Pro (si Free)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: theme.alternate)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                onPressed: () => _openPublicStore(store),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('Ver tienda pública',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.primaryText,
                  side: BorderSide(color: theme.alternate),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
              if (store != null && !store.isPro) ...[
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: () => _selectSection(AdminSection.planes),
                  icon: const Icon(Icons.workspace_premium_rounded, size: 16),
                  label: const Text('Pasar a Plan Pro',
                      style:
                          TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.platformPrimary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSidebarTile({
    required FlutterFlowTheme theme,
    required _AdminNavItem item,
    required bool selected,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected
            ? theme.platformPrimary.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () => _selectSection(item.section),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                Icon(
                  selected ? item.activeIcon : item.icon,
                  size: 19,
                  color:
                      selected ? theme.platformPrimary : theme.secondaryText,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                      color:
                          selected ? theme.platformPrimary : theme.primaryText,
                    ),
                  ),
                ),
                if (item.badge != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.platformPrimary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      item.badge!,
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: theme.platformPrimary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar({
    required FlutterFlowTheme theme,
    required StoreData? store,
    required bool isDesktop,
    required AdminSection section,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveRate = ExchangeRateService.resolveEffectiveRateSync(
      store: store,
      bcvRate: ExchangeRateService.instance.cachedBcvRate,
    );
    final isManualRate = store?.tasaModo == 'manual' && (store?.tasaManual ?? 0) > 0;

    return Container(
      height: 60,
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 22 : 10),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        border: Border(bottom: BorderSide(color: theme.alternate)),
      ),
      child: Row(
        children: [
          if (!isDesktop)
            IconButton(
              icon: Icon(Icons.menu_rounded, color: theme.primaryText),
              tooltip: 'Menú del panel',
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            ),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    _sectionTitle(section),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.interTight(
                      fontSize: isDesktop ? 19 : 16.5,
                      fontWeight: FontWeight.w700,
                      color: theme.primaryText,
                    ),
                  ),
                ),
                if (isDesktop && store != null && store.activa) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: theme.successContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: theme.success,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Tienda en línea',
                          style: GoogleFonts.inter(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: theme.onSuccessContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Píldora de tasa BCV / Manual en vivo
          if (effectiveRate > 0)
            InkWell(
              onTap: () => _selectSection(AdminSection.pagosBcv),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: theme.primaryBackground,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: theme.alternate),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.currency_exchange_rounded,
                      size: 13.5,
                      color: isManualRate
                          ? theme.warning
                          : theme.platformPrimary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${isManualRate ? 'Manual' : 'BCV'} ${ExchangeRateService.formatRate(effectiveRate)}',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: theme.primaryText,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (store != null && isDesktop) ...[
            const SizedBox(width: 6),
            IconButton(
              icon: Icon(Icons.qr_code_2_rounded,
                  size: 21, color: theme.secondaryText),
              tooltip: 'Compartir enlace y QR',
              onPressed: () => StoreShareDialog.show(context, store),
            ),
          ],

          IconButton(
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              size: 20,
              color: theme.secondaryText,
            ),
            tooltip: isDark ? 'Modo claro' : 'Modo oscuro',
            onPressed: () {
              MyApp.of(context)
                  .setThemeMode(isDark ? ThemeMode.light : ThemeMode.dark);
            },
          ),

          const NotificationBadgeWidget(),
          const UserProfileWidget(),
        ],
      ),
    );
  }

  List<_AdminNavItem> _buildMobileQuickTabs(List<_AdminNavItem> visible) {
    final priority = <AdminSection>[
      AdminSection.resumen,
      AdminSection.pagos,
      AdminSection.portada,
      AdminSection.productos,
      AdminSection.promociones,
      AdminSection.despachos,
    ];
    final result = <_AdminNavItem>[];
    for (final s in priority) {
      if (result.length >= 4) break;
      final match = visible.where((v) => v.section == s);
      if (match.isNotEmpty) {
        result.add(match.first);
      }
    }
    return result;
  }

  Widget _buildMobileBottomBar(
    FlutterFlowTheme theme,
    List<_AdminNavItem> quickTabs,
    AdminSection activeSection,
  ) {
    final idx = quickTabs.indexWhere((t) => t.section == activeSection);
    final currentIndex = idx >= 0 ? idx : quickTabs.length;

    return Container(
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        border: Border(top: BorderSide(color: theme.alternate)),
      ),
      child: BottomNavigationBar(
        currentIndex: currentIndex,
        type: BottomNavigationBarType.fixed,
        backgroundColor: theme.secondaryBackground,
        selectedItemColor: theme.platformPrimary,
        unselectedItemColor: theme.secondaryText,
        selectedFontSize: 11.5,
        unselectedFontSize: 11,
        elevation: 0,
        onTap: (i) {
          if (i < quickTabs.length) {
            _selectSection(quickTabs[i].section);
          } else {
            _scaffoldKey.currentState?.openDrawer();
          }
        },
        items: [
          for (final t in quickTabs)
            BottomNavigationBarItem(
              icon: Icon(t.icon, size: 22),
              activeIcon: Icon(t.activeIcon, size: 22),
              label: t.section == AdminSection.portada ? 'Portada' : t.label,
            ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.apps_rounded, size: 22),
            label: 'Más',
          ),
        ],
      ),
    );
  }
}
