import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/main.dart';
import 'package:baul_pandora/pages/legal/legal_document_page.dart';
import 'package:baul_pandora/pages/login_page/login_page_widget.dart';
import 'package:baul_pandora/pages/store_register/store_register_widget.dart';

class LandingPageWidget extends StatefulWidget {
  const LandingPageWidget({super.key});

  static const String routeName = 'landingPage';
  static const String routePath = '/inicio';

  @override
  State<LandingPageWidget> createState() => _LandingPageWidgetState();
}

class _LandingPageWidgetState extends State<LandingPageWidget> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _featuresKey = GlobalKey();
  final GlobalKey _pricingKey = GlobalKey();
  final GlobalKey _legalKey = GlobalKey();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  void _goToLogin() {
    context.pushNamed(
      LoginPageWidget.routeName,
      queryParameters: {'isClientStoreMode': 'false'},
    );
  }

  void _goToRegisterStore() {
    context.pushNamed(StoreRegisterWidget.routeName);
  }

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 960;
    final isTablet = screenWidth >= 640 && screenWidth < 960;

    const brandPrimary = Color(0xFF4F46E5);
    const brandAccent = Color(0xFF0EA5E9);

    return Scaffold(
      backgroundColor: theme.primaryBackground,
      body: SafeArea(
        child: Column(
          children: [
            // Barra de navegación superior
            _buildTopBar(context, theme, isDark, isDesktop, brandPrimary),
            Expanded(
              child: SingleChildScrollView(
                controller: _scrollController,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Hero
                    _buildHeroSection(
                      context,
                      theme,
                      isDark,
                      isDesktop,
                      brandPrimary,
                      brandAccent,
                    ),

                    // 2. Características
                    Container(
                      key: _featuresKey,
                      padding: EdgeInsets.symmetric(
                        horizontal: isDesktop ? 48 : 20,
                        vertical: isDesktop ? 72 : 48,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1180),
                          child: _buildFeaturesSection(
                            theme,
                            isDesktop,
                            isTablet,
                            brandPrimary,
                          ),
                        ),
                      ),
                    ),

                    // 3. Planes (Gratis vs Pro)
                    Container(
                      key: _pricingKey,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.03)
                          : const Color(0xFFF1F5F9),
                      padding: EdgeInsets.symmetric(
                        horizontal: isDesktop ? 48 : 20,
                        vertical: isDesktop ? 72 : 48,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1020),
                          child: _buildPricingSection(
                            theme,
                            isDark,
                            isDesktop,
                            brandPrimary,
                          ),
                        ),
                      ),
                    ),

                    // 4. CTA Final
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: isDesktop ? 48 : 20,
                        vertical: isDesktop ? 64 : 44,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1020),
                          child: _buildFinalCta(theme, isDesktop, brandPrimary, brandAccent),
                        ),
                      ),
                    ),

                    // 5. Footer Legal Permanente (Visible sin login para verificación Google OAuth)
                    Container(
                      key: _legalKey,
                      child: _buildFooter(context, theme, isDark, isDesktop),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    FlutterFlowTheme theme,
    bool isDark,
    bool isDesktop,
    Color brandPrimary,
  ) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        border: Border(bottom: BorderSide(color: theme.alternate)),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 40 : 16,
        vertical: 12,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Row(
            children: [
              // Marca Bottekia
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      'assets/images/bottekia_logo.png',
                      width: 36,
                      height: 36,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Bottekia',
                    style: GoogleFonts.interTight(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: theme.primaryText,
                    ),
                  ),
                ],
              ),

              if (isDesktop) ...[
                const SizedBox(width: 40),
                TextButton(
                  onPressed: () => _scrollTo(_featuresKey),
                  child: Text(
                    'Funciones',
                    style: GoogleFonts.inter(
                      color: theme.secondaryText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => _scrollTo(_pricingKey),
                  child: Text(
                    'Planes',
                    style: GoogleFonts.inter(
                      color: theme.secondaryText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => _scrollTo(_legalKey),
                  child: Text(
                    'Políticas y Legal',
                    style: GoogleFonts.inter(
                      color: theme.secondaryText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],

              const Spacer(),

              IconButton(
                tooltip: isDark ? 'Cambiar a modo claro' : 'Cambiar a modo oscuro',
                icon: Icon(
                  isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                  color: theme.secondaryText,
                  size: 20,
                ),
                onPressed: () {
                  MyApp.of(context).setThemeMode(
                    isDark ? ThemeMode.light : ThemeMode.dark,
                  );
                },
              ),
              const SizedBox(width: 4),
              TextButton(
                onPressed: _goToLogin,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.symmetric(
                    horizontal: isDesktop ? 16 : 10,
                    vertical: 10,
                  ),
                ),
                child: Text(
                  'Iniciar sesión',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w600,
                    color: theme.primaryText,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              ElevatedButton(
                onPressed: _goToRegisterStore,
                style: ElevatedButton.styleFrom(
                  backgroundColor: brandPrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: EdgeInsets.symmetric(
                    horizontal: isDesktop ? 20 : 12,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  isDesktop ? 'Crear mi tienda gratis' : 'Crear tienda',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w700,
                    fontSize: isDesktop ? 14 : 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroSection(
    BuildContext context,
    FlutterFlowTheme theme,
    bool isDark,
    bool isDesktop,
    Color brandPrimary,
    Color brandAccent,
  ) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF0F172A), const Color(0xFF1E1B4B)]
              : [const Color(0xFFEEF2FF), const Color(0xFFF8FAFC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 48 : 20,
        vertical: isDesktop ? 76 : 44,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: isDesktop
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      flex: 6,
                      child: _buildHeroCopy(theme, isDark, isDesktop, brandPrimary),
                    ),
                    const SizedBox(width: 48),
                    Expanded(
                      flex: 5,
                      child: _buildHeroMockup(theme, isDark, brandPrimary, brandAccent),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeroCopy(theme, isDark, isDesktop, brandPrimary),
                    const SizedBox(height: 36),
                    _buildHeroMockup(theme, isDark, brandPrimary, brandAccent),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildHeroCopy(
    FlutterFlowTheme theme,
    bool isDark,
    bool isDesktop,
    Color brandPrimary,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: brandPrimary.withValues(alpha: isDark ? 0.25 : 0.10),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: brandPrimary.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome_rounded, size: 15, color: isDark ? Colors.indigo.shade200 : brandPrimary),
              const SizedBox(width: 6),
              Text(
                'Tu tienda online con catálogo, WhatsApp e IA',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.indigo.shade100 : brandPrimary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Crea tu tienda online en minutos y vende sin comisiones.',
          style: GoogleFonts.interTight(
            fontSize: isDesktop ? 48 : 34,
            fontWeight: FontWeight.w800,
            height: 1.12,
            letterSpacing: -1.0,
            color: theme.primaryText,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Comparte tu enlace propio bottekia.com/t/tu-marca, gestiona tu inventario en tiempo real, recibe pedidos organizados por web o WhatsApp y verifica pagos automáticamente con inteligencia artificial.',
          style: GoogleFonts.inter(
            fontSize: isDesktop ? 17 : 15,
            height: 1.55,
            color: theme.secondaryText,
          ),
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ElevatedButton.icon(
              onPressed: _goToRegisterStore,
              icon: const Icon(Icons.storefront_rounded, size: 20),
              label: const Text('Crear mi tienda gratis'),
              style: ElevatedButton.styleFrom(
                backgroundColor: brandPrimary,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
                textStyle: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _goToLogin,
              icon: const Icon(Icons.login_rounded, size: 20),
              label: const Text('Iniciar sesión'),
              style: OutlinedButton.styleFrom(
                foregroundColor: theme.primaryText,
                side: BorderSide(color: theme.alternate, width: 1.5),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                textStyle: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 18,
          runSpacing: 8,
          children: [
            _buildTrustChip(theme, Icons.check_circle_outline_rounded, 'Gratis hasta 100 productos'),
            _buildTrustChip(theme, Icons.check_circle_outline_rounded, 'Sin comisiones por venta'),
            _buildTrustChip(theme, Icons.check_circle_outline_rounded, 'Listo para móvil y web'),
          ],
        ),
      ],
    );
  }

  Widget _buildTrustChip(FlutterFlowTheme theme, IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF16A34A)),
        const SizedBox(width: 6),
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: theme.secondaryText,
          ),
        ),
      ],
    );
  }

  Widget _buildHeroMockup(
    FlutterFlowTheme theme,
    bool isDark,
    Color brandPrimary,
    Color brandAccent,
  ) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.alternate),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Barra simulada de navegador
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: theme.primaryBackground,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: theme.alternate),
            ),
            child: Row(
              children: [
                const Icon(Icons.lock_rounded, size: 14, color: Color(0xFF16A34A)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'https://bottekia.com/t/tu-tienda',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.primaryText,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16A34A).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'EN VIVO',
                    style: GoogleFonts.inter(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF16A34A),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          // Banner simulado
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [brandPrimary, brandAccent],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.storefront_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tu Marca Oficial',
                        style: GoogleFonts.interTight(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Catálogo interactivo • Pedidos directos',
                        style: GoogleFonts.inter(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.qr_code_2_rounded, color: Colors.white, size: 32),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Tarjetas de flujo destacado
          _buildPreviewStatRow(
            theme,
            icon: Icons.bolt_rounded,
            color: Colors.amber.shade700,
            title: 'Carga de catálogo con IA',
            subtitle: 'Sube una foto y genera título, categoría y descripción',
          ),
          const SizedBox(height: 10),
          _buildPreviewStatRow(
            theme,
            icon: Icons.verified_user_rounded,
            color: const Color(0xFF16A34A),
            title: 'Verificación de comprobantes + Stock seguro',
            subtitle: 'Inventario sincronizado sin ventas duplicadas',
          ),
          const SizedBox(height: 10),
          _buildPreviewStatRow(
            theme,
            icon: Icons.groups_rounded,
            color: brandPrimary,
            title: 'Equipo con roles y permisos',
            subtitle: 'Asigna cajeros, despachadores y administradores',
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewStatRow(
    FlutterFlowTheme theme, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.primaryBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.alternate),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: theme.primaryText,
                  ),
                ),
                Text(
                  subtitle,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: theme.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeaturesSection(
    FlutterFlowTheme theme,
    bool isDesktop,
    bool isTablet,
    Color brandPrimary,
  ) {
    final features = [
      (
        Icons.link_rounded,
        'Enlace propio y código QR',
        'Cada comercio recibe su enlace único bottekia.com/t/tu-tienda y enlaces individuales por producto listos para compartir en redes.',
      ),
      (
        Icons.chat_bubble_outline_rounded,
        'Checkout web y WhatsApp',
        'Tus clientes compran sin fricción desde el navegador o envían el pedido detallado directo a tu WhatsApp con el stock ya descontado.',
      ),
      (
        Icons.auto_awesome_rounded,
        'Inteligencia Artificial integrada',
        'Analiza fotos de productos al instante y valida comprobantes de Pago Móvil, Binance, Zelle o transferencias.',
      ),
      (
        Icons.tune_rounded,
        'Módulos 100% opcionales',
        'Activa o desactiva apartados, compras como invitado, métodos de pago privados, WooCommerce o Shopify según tu negocio.',
      ),
      (
        Icons.admin_panel_settings_outlined,
        'Equipo y permisos granulares',
        'Agrega colaboradores con permisos específicos para confirmar pagos, gestionar despachos o actualizar inventario.',
      ),
      (
        Icons.language_rounded,
        'Dominio propio sin hosting extra',
        'En Plan Pro conecta tu propio dominio con certificado HTTPS automático o solicita que registremos uno por ti.',
      ),
    ];

    final crossAxisCount = isDesktop ? 3 : (isTablet ? 2 : 1);

    return Column(
      children: [
        Text(
          'Todo lo que necesitas para vender en línea',
          textAlign: TextAlign.center,
          style: GoogleFonts.interTight(
            fontSize: isDesktop ? 34 : 26,
            fontWeight: FontWeight.w800,
            color: theme.primaryText,
          ),
        ),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Text(
            'Diseñado para emprendedores y comercios que buscan una tienda rápida, profesional y fácil de administrar desde el teléfono o la computadora.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 15,
              height: 1.5,
              color: theme.secondaryText,
            ),
          ),
        ),
        const SizedBox(height: 36),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: features.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 20,
            mainAxisSpacing: 20,
            mainAxisExtent: 190,
          ),
          itemBuilder: (context, index) {
            final item = features[index];
            return Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: theme.secondaryBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: theme.alternate),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: brandPrimary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(item.$1, color: brandPrimary, size: 22),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    item.$2,
                    style: GoogleFonts.interTight(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: theme.primaryText,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Text(
                      item.$3,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        height: 1.45,
                        color: theme.secondaryText,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildPricingSection(
    FlutterFlowTheme theme,
    bool isDark,
    bool isDesktop,
    Color brandPrimary,
  ) {
    final freeCard = _buildPlanCard(
      theme: theme,
      isHighlighted: false,
      accentColor: const Color(0xFF16A34A),
      badge: 'IDEAL PARA EMPEZAR',
      title: 'Plan Gratis',
      price: '\$0',
      period: '/ mes',
      description: 'Lanza tu catálogo hoy mismo sin tarjeta de crédito.',
      features: const [
        '1 tienda activa con URL bottekia.com/t/tu-tienda',
        'Hasta 100 productos publicados',
        'Hasta 2 colaboradores / administradores',
        'Pedidos por web y WhatsApp + control de stock',
        'Código QR y enlace compartible por producto',
        'Anuncios discretos fuera del checkout',
      ],
      ctaText: 'Crear tienda gratis',
      onPressed: _goToRegisterStore,
    );

    final proCard = _buildPlanCard(
      theme: theme,
      isHighlighted: true,
      accentColor: brandPrimary,
      badge: 'PARA CRECER SIN LÍMITES',
      title: 'Plan Pro',
      price: 'Pro',
      period: 'suscripción mensual',
      description: 'Marca 100% propia, sin anuncios y con integraciones avanzadas.',
      features: const [
        '0 anuncios en tu tienda y catálogo',
        'Productos ilimitados y múltiples tiendas',
        'Dominio propio con certificado HTTPS automático',
        'Sincronización con WooCommerce y Shopify',
        'Diseños avanzados de portada y branding completo',
        'Mayor cuota de IA para productos y comprobantes',
      ],
      ctaText: 'Comenzar y actualizar luego',
      onPressed: _goToRegisterStore,
    );

    return Column(
      children: [
        Text(
          'Empieza gratis, crece cuando tu negocio lo necesite',
          textAlign: TextAlign.center,
          style: GoogleFonts.interTight(
            fontSize: isDesktop ? 34 : 26,
            fontWeight: FontWeight.w800,
            color: theme.primaryText,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Sin comisiones escondidas por tus ventas. Tú recibes el 100% de tus pagos directamente.',
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: 15,
            color: theme.secondaryText,
          ),
        ),
        const SizedBox(height: 36),
        if (isDesktop)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: freeCard),
              const SizedBox(width: 24),
              Expanded(child: proCard),
            ],
          )
        else ...[
          freeCard,
          const SizedBox(height: 20),
          proCard,
        ],
      ],
    );
  }

  Widget _buildPlanCard({
    required FlutterFlowTheme theme,
    required bool isHighlighted,
    required Color accentColor,
    required String badge,
    required String title,
    required String price,
    required String period,
    required String description,
    required List<String> features,
    required String ctaText,
    required VoidCallback onPressed,
  }) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isHighlighted ? accentColor : theme.alternate,
          width: isHighlighted ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badge,
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: accentColor,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: GoogleFonts.interTight(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: theme.primaryText,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                price,
                style: GoogleFonts.interTight(
                  fontSize: 36,
                  fontWeight: FontWeight.w900,
                  color: theme.primaryText,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                period,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  color: theme.secondaryText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: GoogleFonts.inter(
              fontSize: 14,
              color: theme.secondaryText,
            ),
          ),
          const Divider(height: 28),
          ...features.map(
            (feat) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_circle_rounded, size: 18, color: accentColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      feat,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        color: theme.primaryText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: isHighlighted ? accentColor : theme.primaryBackground,
                foregroundColor: isHighlighted ? Colors.white : theme.primaryText,
                elevation: 0,
                side: isHighlighted ? null : BorderSide(color: theme.alternate),
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                ctaText,
                style: GoogleFonts.inter(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFinalCta(
    FlutterFlowTheme theme,
    bool isDesktop,
    Color brandPrimary,
    Color brandAccent,
  ) {
    return Container(
      padding: EdgeInsets.all(isDesktop ? 44 : 26),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [brandPrimary, brandAccent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Text(
            '¿Listo para abrir tu tienda en Bottekia?',
            textAlign: TextAlign.center,
            style: GoogleFonts.interTight(
              fontSize: isDesktop ? 32 : 24,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Regístrate en menos de 2 minutos, sube tus primeros productos y empieza a compartir tu catálogo.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 15,
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: _goToRegisterStore,
                icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                label: const Text('Crear mi tienda gratis'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: brandPrimary,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
                  textStyle: GoogleFonts.inter(fontWeight: FontWeight.w800),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              OutlinedButton(
                onPressed: _goToLogin,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
                  textStyle: GoogleFonts.inter(fontWeight: FontWeight.w700),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Ya tengo una cuenta'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(
    BuildContext context,
    FlutterFlowTheme theme,
    bool isDark,
    bool isDesktop,
  ) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        border: Border(top: BorderSide(color: theme.alternate)),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 48 : 20,
        vertical: 36,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 32,
                runSpacing: 20,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset(
                          'assets/images/bottekia_logo.png',
                          width: 30,
                          height: 30,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Bottekia',
                            style: GoogleFonts.interTight(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: theme.primaryText,
                            ),
                          ),
                          Text(
                            'Plataforma de tiendas online • bottekia.com',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: theme.secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      _footerLink(
                        theme,
                        'Política de Privacidad',
                        () => context.pushNamed(LegalDocumentPage.privacyRouteName),
                      ),
                      _footerLink(
                        theme,
                        'Términos y Condiciones',
                        () => context.pushNamed(LegalDocumentPage.termsRouteName),
                      ),
                      _footerLink(
                        theme,
                        'Política de Seguridad',
                        () => context.pushNamed(LegalDocumentPage.securityRouteName),
                      ),
                    ],
                  ),
                ],
              ),
              const Divider(height: 32),
              Text(
                '© ${DateTime.now().year} Bottekia. Todos los derechos reservados. Cada comercio publicado es responsable de sus productos, precios, envíos y garantías conforme a nuestros Términos y Condiciones.',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: theme.secondaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _footerLink(
    FlutterFlowTheme theme,
    String label,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: theme.primary,
            decoration: TextDecoration.underline,
          ),
        ),
      ),
    );
  }
}
