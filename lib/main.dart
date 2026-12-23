import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'auth/supabase_auth/supabase_user_provider.dart';
import 'auth/supabase_auth/auth_util.dart';

import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'flutter_flow/flutter_flow_util.dart';
import 'package:baul_pandora/pages/administracion/admin_pagos_page.dart';
import 'package:baul_pandora/pages/administracion/admin_despachos_page.dart';
import 'package:baul_pandora/pages/administracion/admin_inventario_page.dart';
import 'package:baul_pandora/pages/administracion/admin_auditoria_page.dart';
import 'package:baul_pandora/pages/administracion/admin_dashboard_page.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';
import 'package:baul_pandora/index.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoRouter.optionURLReflectsImperativeAPIs = true;
  usePathUrlStrategy();

  // Inicializar DotEnv (en Web puede fallar si el servidor bloquea dotfiles como .env; se usan --dart-define)
  try {
    await dotenv.load(fileName: ".env");
  } catch (_) {}

  // 1. Inicializar Supabase de forma segura
  try {
    await SupaFlow.initialize();
  } catch (e) {
    runApp(_StartupErrorApp(errorMessage: e.toString()));
    return;
  }

  await FlutterFlowTheme.initialize();

  final appState = FFAppState(); // Initialize FFAppState
  await appState.initializePersistedState();

  // 2. Resolución automática de dominio personalizado (ej: mitienda.com -> catálogo público)
  if (kIsWeb) {
    final host = Uri.base.host;
    if (StoreService.isCustomStoreHost(host)) {
      try {
        final domainStore = await StoreService.instance.getStoreByDomain(host);
        if (domainStore != null && domainStore.activa) {
          appState.activeStoreId = domainStore.id;
          appState.activeStoreSlug = domainStore.slug;
          StoreThemeService.instance.setStore(domainStore);
          AppStateNotifier.instance.customDomainStore = domainStore;
        }
      } catch (e) {
        debugPrint('Error resolviendo dominio personalizado ($host): $e');
      }
    }
  }

  runApp(ChangeNotifierProvider(
    create: (context) => appState,
    child: const MyApp(),
  ));
}

class _StartupErrorApp extends StatelessWidget {
  const _StartupErrorApp({required this.errorMessage});

  final String errorMessage;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Bottekia',
      home: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_rounded, size: 52, color: Color(0xFF4F46E5)),
                    const SizedBox(height: 16),
                    const Text(
                      'Bottekia está en mantenimiento',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      errorMessage,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  State<MyApp> createState() => _MyAppState();

  static _MyAppState of(BuildContext context) =>
      context.findAncestorStateOfType<_MyAppState>()!;
}

class _MyAppState extends State<MyApp> {
  ThemeMode _themeMode = FlutterFlowTheme.themeMode;

  late AppStateNotifier _appStateNotifier;
  late GoRouter _router;
  String getRoute([RouteMatch? routeMatch]) {
    final RouteMatch lastMatch =
        routeMatch ?? _router.routerDelegate.currentConfiguration.last;
    final RouteMatchList matchList = lastMatch is ImperativeRouteMatch
        ? lastMatch.matches
        : _router.routerDelegate.currentConfiguration;
    return matchList.uri.toString();
  }

  List<String> getRouteStack() =>
      _router.routerDelegate.currentConfiguration.matches
          .map((e) => getRoute(e))
          .toList();
  late Stream<BaseAuthUser> userStream;
  StreamSubscription<BaseAuthUser>? _userSub;
  StreamSubscription? _jwtSub;
  StreamSubscription<AuthState>? _authEventSub;

  @override
  void initState() {
    super.initState();

    _appStateNotifier = AppStateNotifier.instance;
    _router = createRouter(_appStateNotifier);
    userStream = baulPandoraSupabaseUserStream();
    _userSub = userStream.listen((user) {
      _appStateNotifier.update(user);
    });
    _jwtSub = jwtTokenStream.listen((_) {});
    _authEventSub = SupaFlow.client.auth.onAuthStateChange.listen((authState) {
      if (authState.event == AuthChangeEvent.passwordRecovery) {
        _router.go(ResetPasswordWidget.routePath);
      }
    });
    Future.delayed(
      const Duration(milliseconds: 1000),
      () => _appStateNotifier.stopShowingSplashImage(),
    );
  }

  @override
  void dispose() {
    _userSub?.cancel();
    _jwtSub?.cancel();
    _authEventSub?.cancel();
    super.dispose();
  }

  void setThemeMode(ThemeMode mode) => safeSetState(() {
        _themeMode = mode;
        FlutterFlowTheme.saveThemeMode(mode);
      });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: StoreThemeService.instance,
      builder: (context, _) {
        return MaterialApp.router(
          debugShowCheckedModeBanner: false,
          title: 'Bottekia',
          locale: const Locale('es', 'ES'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('es', 'ES'),
            Locale('en', 'US'),
          ],
          theme: ThemeData(
            brightness: Brightness.light,
            useMaterial3: false,
          ),
          darkTheme: ThemeData(
            brightness: Brightness.dark,
            useMaterial3: false,
          ),
          themeMode: _themeMode,
          routerConfig: _router,
        );
      },
    );
  }
}

class NavBarPage extends StatefulWidget {
  const NavBarPage({
    super.key,
    this.initialPage,
    this.page,
    this.disableResizeToAvoidBottomInset = false,
  });

  final String? initialPage;
  final Widget? page;
  final bool disableResizeToAvoidBottomInset;

  @override
  _NavBarPageState createState() => _NavBarPageState();
}

/// This is the private State class that goes with NavBarPage.
class _NavBarPageState extends State<NavBarPage> {
  String _currentPageName = 'mainHomePage';
  late Widget? _currentPage;

  @override
  void initState() {
    super.initState();
    _currentPageName = widget.initialPage ?? _currentPageName;
    _currentPage = widget.page;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppStateNotifier.instance,
      builder: (context, _) {
        final isAdmin = AppStateNotifier.instance.hasAdminAccess;

        // Redirección automática si un admin cae en una ruta de cliente o viceversa
        if (isAdmin &&
            ![
              'mainHomePage',
              'administracion',
              'adminDashboard',
              'adminPagos',
              'adminDespachos',
              'adminInventario',
              'adminAuditoria',
              'mainProfile'
            ].contains(_currentPageName)) {
          _currentPageName = 'mainHomePage';
        } else if (!isAdmin &&
            ![
              'mainHomePage',
              'mainFavorites',
              'mainOrderHistory',
              'mainProfile'
            ].contains(_currentPageName)) {
          _currentPageName = 'mainHomePage';
        }

        final adminTabs = {
          'mainHomePage': const MainHomePageWidget(),
          'administracion': const AdministracionWidget(),
          'adminDashboard': const AdminDashboardPage(),
          'adminPagos': const AdminPagosPage(),
          'adminDespachos': const AdminDespachosPage(),
          'adminInventario': const AdminInventarioPage(),
          'adminAuditoria': const AdminAuditoriaPage(),
          'mainProfile': const MainProfileWidget(),
        };

        final adminBottomKeys = [
          'mainHomePage',
          'adminPagos',
          'adminDespachos',
          'adminInventario',
          'mainProfile'
        ];

        final clientTabs = {
          'mainHomePage': const MainHomePageWidget(),
          'mainFavorites': const MainFavoritesWidget(),
          'mainOrderHistory': const MainOrderHistoryWidget(),
          'mainProfile': const MainProfileWidget(),
        };

        final activeTabs = isAdmin ? adminTabs : clientTabs;
        final bottomNavKeys = isAdmin
            ? adminBottomKeys
            : [
                'mainHomePage',
                'mainFavorites',
                'mainOrderHistory',
                'mainProfile'
              ];
        final currentBottomIndex = bottomNavKeys.indexOf(_currentPageName);

        return Scaffold(
          resizeToAvoidBottomInset: !widget.disableResizeToAvoidBottomInset,
          body: _currentPage ?? activeTabs[_currentPageName],
          bottomNavigationBar: Visibility(
            visible: responsiveVisibility(
              context: context,
              tabletLandscape: false,
              desktop: false,
            ),
            child: isAdmin
                ? BottomNavigationBar(
                    currentIndex:
                        currentBottomIndex == -1 ? 0 : currentBottomIndex,
                    onTap: (i) => safeSetState(() {
                      _currentPage = null;
                      _currentPageName = bottomNavKeys[i];
                    }),
                    backgroundColor:
                        FlutterFlowTheme.of(context).primaryBackground,
                    selectedItemColor: FlutterFlowTheme.of(context).primary,
                    unselectedItemColor:
                        FlutterFlowTheme.of(context).secondaryText,
                    showSelectedLabels: true,
                    showUnselectedLabels: true,
                    type: BottomNavigationBarType.fixed,
                    items: const [
                      BottomNavigationBarItem(
                          icon: Icon(Icons.storefront_outlined, size: 24.0),
                          label: 'Tienda'),
                      BottomNavigationBarItem(
                          icon: Icon(Icons.payments_outlined, size: 24.0),
                          label: 'Pagos'),
                      BottomNavigationBarItem(
                          icon: Icon(Icons.local_shipping_outlined, size: 24.0),
                          label: 'Despachos'),
                      BottomNavigationBarItem(
                          icon: Icon(Icons.inventory_2_outlined, size: 24.0),
                          label: 'Inventario'),
                      BottomNavigationBarItem(
                          icon: Icon(Icons.account_circle_outlined, size: 24.0),
                          label: 'Perfil'),
                    ],
                  )
                : BottomNavigationBar(
                    currentIndex:
                        currentBottomIndex == -1 ? 0 : currentBottomIndex,
                    onTap: (i) => safeSetState(() {
                      _currentPage = null;
                      _currentPageName = bottomNavKeys[i];
                    }),
                    backgroundColor:
                        FlutterFlowTheme.of(context).primaryBackground,
                    selectedItemColor: FlutterFlowTheme.of(context).primary,
                    unselectedItemColor:
                        FlutterFlowTheme.of(context).secondaryText,
                    showSelectedLabels: true,
                    showUnselectedLabels: true,
                    type: BottomNavigationBarType.fixed,
                    items: const [
                      BottomNavigationBarItem(
                          icon: Icon(Icons.home_outlined, size: 24.0),
                          label: 'Inicio'),
                      BottomNavigationBarItem(
                          icon: Icon(Icons.favorite_border, size: 24.0),
                          label: 'Favoritos'),
                      BottomNavigationBarItem(
                          icon: Icon(Icons.history_rounded, size: 24.0),
                          label: 'Historial'),
                      BottomNavigationBarItem(
                          icon: Icon(Icons.account_circle_outlined, size: 24.0),
                          label: 'Perfil'),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
