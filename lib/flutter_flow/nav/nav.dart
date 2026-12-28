import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:baul_pandora/backend/schema/structs/index.dart';

import 'package:baul_pandora/backend/supabase/supabase.dart';
import 'package:baul_pandora/backend/supabase/database/tables/usuarios.dart';

import 'package:baul_pandora/auth/base_auth_user_provider.dart';

import 'package:baul_pandora/main.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_theme.dart';
import 'package:baul_pandora/flutter_flow/flutter_flow_util.dart';

import 'package:baul_pandora/index.dart';
import 'package:baul_pandora/pages/administracion/admin_pagos_page.dart';
import 'package:baul_pandora/pages/administracion/admin_despachos_page.dart';
import 'package:baul_pandora/pages/administracion/admin_inventario_page.dart';
import 'package:baul_pandora/pages/administracion/admin_integraciones_page.dart';
import 'package:baul_pandora/pages/administracion/admin_dashboard_page.dart';
import 'package:baul_pandora/pages/store_register/store_register_widget.dart';
import 'package:baul_pandora/services/notification_service.dart';
import 'package:baul_pandora/services/store_service.dart';
import 'package:baul_pandora/services/store_theme_service.dart';

export 'package:go_router/go_router.dart';
export 'serialization_util.dart';

const kTransitionInfoKey = '__transition_info__';

GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// Valida que una ruta de redirección sea interna, segura y libre de manipulación
/// (rechaza esquemas externos, protocol-relative `//`, backslashes y parámetros sensibles de pago).
bool isSafeInternalRoute(String? path) {
  if (path == null) return false;
  final trimmed = path.trim();
  if (trimmed.isEmpty || !trimmed.startsWith('/')) return false;
  if (trimmed.startsWith('//') || trimmed.contains('\\')) return false;
  if (trimmed.contains('\n') || trimmed.contains('\r')) return false;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.hasScheme || uri.host.isNotEmpty) return false;
  final lowerQuery = uri.query.toLowerCase();
  if (lowerQuery.contains('totalpagado=') || lowerQuery.contains('bcvrate=')) {
    return false;
  }
  return true;
}

class AppStateNotifier extends ChangeNotifier {
  AppStateNotifier._();

  static AppStateNotifier? _instance;
  static AppStateNotifier get instance => _instance ??= AppStateNotifier._();

  BaseAuthUser? initialUser;
  BaseAuthUser? user;
  UsuariosRow? currentUserRow;
  StoreData? currentStore;
  StoreData? customDomainStore;
  Map<String, bool> activePermissions = const {};
  bool get hasStore => currentStore != null;
  bool get isSuperAdmin => currentUserRow?.isSuperAdmin ?? false;
  bool get hasAdminAccess => loggedIn && (isSuperAdmin || hasStore);

  bool hasPermission(String permission) {
    if (!loggedIn) return false;
    if (isSuperAdmin) return true;
    if (currentStore != null && currentStore!.duenoId == user?.uid) {
      return true;
    }
    return activePermissions[permission] == true;
  }

  bool showSplashImage = true;
  String? _redirectLocation;

  /// Determines whether the app will refresh and build again when a sign
  /// in or sign out happens. This is useful when the app is launched or
  /// on an unexpected logout. However, this must be turned off when we
  /// intend to sign in/out and then navigate or perform any actions after.
  /// Otherwise, this will trigger a refresh and interrupt the action(s).
  bool notifyOnAuthChange = true;

  bool get loading => user == null || showSplashImage;
  bool get loggedIn => user?.loggedIn ?? false;
  bool get initiallyLoggedIn => initialUser?.loggedIn ?? false;
  bool get shouldRedirect => loggedIn && _redirectLocation != null;

  String getRedirectLocation() => _redirectLocation!;
  bool hasRedirect() => _redirectLocation != null;
  void setRedirectLocationIfUnset(String loc) {
    if (isSafeInternalRoute(loc)) {
      _redirectLocation ??= loc;
    }
  }
  void clearRedirectLocation() => _redirectLocation = null;

  /// Mark as not needing to notify on a sign in / out when we intend
  /// to perform subsequent actions (such as navigation) afterwards.
  void updateNotifyOnAuthChange(bool notify) => notifyOnAuthChange = notify;

  Future<void> update(BaseAuthUser newUser) async {
    initialUser ??= newUser;
    user = newUser;

    if (user?.uid != null) {
      try {
        var data = await SupaFlow.client
            .from('usuarios')
            .select()
            .eq('id', user!.uid as String)
            .maybeSingle();

        // Si el usuario no tiene fila en usuarios, crearla inmediatamente
        if (data == null) {
          final currentUserObj = SupaFlow.client.auth.currentUser;
          if (currentUserObj != null) {
            final metadata = currentUserObj.userMetadata ?? {};
            final fullName = metadata['display_name']?.toString() ??
                metadata['full_name']?.toString() ??
                metadata['name']?.toString() ??
                metadata['nombre_completo']?.toString() ??
                (currentUserObj.email != null && currentUserObj.email!.contains('@')
                    ? currentUserObj.email!.split('@').first
                    : 'Usuario');
            final avatarUrl = metadata['avatar_url']?.toString() ??
                metadata['picture']?.toString() ??
                metadata['photo_path']?.toString();

            await SupaFlow.client.from('usuarios').upsert({
              'id': user!.uid as String,
              'email': currentUserObj.email,
              'nombre_completo': fullName,
              if (avatarUrl != null && avatarUrl.isNotEmpty) 'photo_path': avatarUrl,
              'rol': 'cliente',
              'created_at': DateTime.now().toIso8601String(),
            });

            data = await SupaFlow.client
                .from('usuarios')
                .select()
                .eq('id', user!.uid as String)
                .maybeSingle();
          }
        }

        if (data != null) {
          currentUserRow = UsuariosRow(data);
        } else {
          currentUserRow = null;
        }

        // Consultar si el usuario posee o administra una tienda registrada
        currentStore = await StoreService.instance.getMyStore();
        if (currentStore != null) {
          if (FFAppState().activeStoreId.isEmpty) {
            FFAppState().activeStoreId = currentStore!.id;
            FFAppState().activeStoreSlug = currentStore!.slug;
            StoreThemeService.instance.setStore(currentStore!);
          }
          activePermissions = await StoreService.instance.getMyPermissionsForStore(
            currentStore!.id,
            userId: user!.uid,
            isSuperAdmin: isSuperAdmin,
          );
        } else {
          activePermissions = const {};
        }

        FFAppState().isAdmin = hasAdminAccess;
        NotificationService.instance.syncForUser(user?.uid);
      } catch (e) {
        currentUserRow = null;
        currentStore = null;
        activePermissions = const {};
        FFAppState().isAdmin = false;
        NotificationService.instance.stopListening();
      }
    } else {
      currentUserRow = null;
      currentStore = null;
      activePermissions = const {};
      FFAppState().isAdmin = false;
      NotificationService.instance.stopListening();
    }

    // Refresh the app on auth change
    notifyListeners();
    updateNotifyOnAuthChange(true);
  }

  void stopShowingSplashImage() {
    showSplashImage = false;
    notifyListeners();
  }
}

Widget _getInitialHomeWidget(AppStateNotifier appStateNotifier) {
  // Si entró desde un dominio personalizado activo, abrir directo su catálogo público
  if (appStateNotifier.customDomainStore != null) {
    return const NavBarPage(initialPage: 'mainHomePage');
  }
  if (!appStateNotifier.loggedIn) {
    return const LandingPageWidget();
  }
  // Si el usuario autenticado posee/administra una tienda o es super_admin ➔ Administración
  if (appStateNotifier.hasAdminAccess) {
    return const AdminDashboardPage();
  }
  // Si es un usuario logueado sin tienda registrada ➔ Vista cliente
  return const NavBarPage(initialPage: 'mainHomePage');
}

Widget _adminGuardFallback(AppStateNotifier appStateNotifier) {
  if (!appStateNotifier.loggedIn) {
    return const LoginPageWidget();
  }
  return const NavBarPage(initialPage: 'mainHomePage');
}

GoRouter createRouter(AppStateNotifier appStateNotifier) => GoRouter(
      initialLocation: '/',
      debugLogDiagnostics: kDebugMode,
      refreshListenable: appStateNotifier,
      navigatorKey: appNavigatorKey,
      errorBuilder: (context, state) => _getInitialHomeWidget(appStateNotifier),
      routes: [
        FFRoute(
          name: '_initialize',
          path: '/',
          builder: (context, _) => _getInitialHomeWidget(appStateNotifier),
        ),
        FFRoute(
          name: LandingPageWidget.routeName,
          path: LandingPageWidget.routePath,
          builder: (context, _) => const LandingPageWidget(),
        ),
        FFRoute(
          name: StorefrontResolverPage.storeRouteName,
          path: StorefrontResolverPage.storeRoutePath,
          builder: (context, params) => StorefrontResolverPage(
            slug: params.getParam('slug', ParamType.String) ?? '',
          ),
        ),
        FFRoute(
          name: StorefrontResolverPage.productRouteName,
          path: StorefrontResolverPage.productRoutePath,
          builder: (context, params) => StorefrontResolverPage(
            slug: params.getParam('slug', ParamType.String) ?? '',
            productId: params.getParam('productId', ParamType.String),
          ),
        ),
        FFRoute(
          name: MainHomePageWidget.routeName,
          path: MainHomePageWidget.routePath,
          builder: (context, params) => params.isEmpty
              ? const NavBarPage(initialPage: 'mainHomePage')
              : const MainHomePageWidget(),
        ),
        FFRoute(
          name: 'searchResults',
          path: '/searchResults',
          builder: (context, params) => SearchResultsWidget(
            searchQuery: params.getParam('q', ParamType.String),
            categoryId: params.getParam('category', ParamType.String),
            minPrice: params.getParam('minPrice', ParamType.double),
            maxPrice: params.getParam('maxPrice', ParamType.double),
            sortBy: params.getParam('sortBy', ParamType.String),
            inStockOnly: params.getParam('inStockOnly', ParamType.bool),
          ),
        ),
        FFRoute(
          name: ProductDetailsWidget.routeName,
          path: ProductDetailsWidget.routePath,
          builder: (context, params) => ProductDetailsWidget(
            productRef: params.getParam<ProductosRow>(
              'productRef',
              ParamType.SupabaseRow,
            ),
            productId: params.getParam<String>(
              'productId',
              ParamType.String,
            ),
          ),
        ),
        FFRoute(
          name: ApartadoPaymentPage.routeName,
          path: ApartadoPaymentPage.routePath,
          builder: (context, params) => ApartadoPaymentPage(
            productIds: params.getParam<List<String>>(
              'productIds',
              ParamType.String,
              isList: true,
            ),
            productIdsJson: params.getParam<String>(
              'productIdsJson',
              ParamType.String,
            ),
            productDetailsJson: params.getParam<String>(
              'productDetailsJson',
              ParamType.String,
            ),
          ),
        ),
        FFRoute(
          name: ProductCreateWidget.routeName,
          path: ProductCreateWidget.routePath,
          builder: (context, params) {
            if (!appStateNotifier.hasAdminAccess) {
              return _adminGuardFallback(appStateNotifier);
            }
            return ProductCreateWidget(
              productRow: params.getParam(
                'productRow',
                ParamType.SupabaseRow,
              ),
            );
          },
        ),
        FFRoute(
          name: CreateProfileWidget.routeName,
          path: CreateProfileWidget.routePath,
          builder: (context, params) => CreateProfileWidget(
            editProfile: params.getParam(
              'editProfile',
              ParamType.bool,
            ),
          ),
        ),
        FFRoute(
          name: MainFavoritesWidget.routeName,
          path: MainFavoritesWidget.routePath,
          builder: (context, params) => params.isEmpty
              ? const NavBarPage(initialPage: 'mainFavorites')
              : const MainFavoritesWidget(),
        ),
        FFRoute(
          name: OrderHistoryDetailsWidget.routeName,
          path: OrderHistoryDetailsWidget.routePath,
          builder: (context, params) => OrderHistoryDetailsWidget(
            orderRef: params.getParam<PedidosRow>(
              'orderRef',
              ParamType.SupabaseRow,
            ),
          ),
        ),
        FFRoute(
          name: SuccessPageWidget.routeName,
          path: SuccessPageWidget.routePath,
          builder: (context, params) => SuccessPageWidget(
            orderTotal: params.getParam(
              'orderTotal',
              ParamType.double,
            ),
          ),
        ),

        FFRoute(
          name: ForgotPasswordWidget.routeName,
          path: ForgotPasswordWidget.routePath,
          builder: (context, params) => const ForgotPasswordWidget(),
        ),
        FFRoute(
          name: ResetPasswordWidget.routeName,
          path: ResetPasswordWidget.routePath,
          builder: (context, params) => const ResetPasswordWidget(),
        ),
        FFRoute(
          name: LegalDocumentPage.privacyRouteName,
          path: LegalDocumentPage.privacyRoutePath,
          builder: (context, params) => const LegalDocumentPage(
            docType: LegalDocType.privacy,
          ),
        ),
        FFRoute(
          name: LegalDocumentPage.termsRouteName,
          path: LegalDocumentPage.termsRoutePath,
          builder: (context, params) => const LegalDocumentPage(
            docType: LegalDocType.terms,
          ),
        ),
        FFRoute(
          name: LegalDocumentPage.securityRouteName,
          path: LegalDocumentPage.securityRoutePath,
          builder: (context, params) => const LegalDocumentPage(
            docType: LegalDocType.security,
          ),
        ),
        FFRoute(
          name: FullCartViewWidget.routeName,
          path: FullCartViewWidget.routePath,
          builder: (context, params) => FullCartViewWidget(
            subPage: params.getParam(
              'subPage',
              ParamType.bool,
            ),
            subPageName: params.getParam(
              'subPageName',
              ParamType.String,
            ),
          ),
        ),
        FFRoute(
          name: CheckoutFullPageWidget.routeName,
          path: CheckoutFullPageWidget.routePath,
          builder: (context, params) => CheckoutFullPageWidget(
            subPage: params.getParam(
              'subPage',
              ParamType.bool,
            ),
            subPageName: params.getParam(
              'subPageName',
              ParamType.String,
            ),
            pedidoId: params.getParam(
              'pedidoId',
              ParamType.String,
            ),
            productIdsJson: params.getParam<String>(
              'productIdsJson',
              ParamType.String,
            ),
          ),
        ),
        FFRoute(
          name: LoginPageWidget.routeName,
          path: LoginPageWidget.routePath,
          builder: (context, params) => LoginPageWidget(
            fromPage: params.getParam('fromPage', ParamType.String),
            isClientStoreMode: params.getParam('isClientStoreMode', ParamType.bool) ??
                (appStateNotifier.customDomainStore != null ||
                    FFAppState().activeStoreId.isNotEmpty),
          ),
        ),
        FFRoute(
          name: MainOrderHistoryWidget.routeName,
          path: MainOrderHistoryWidget.routePath,
          builder: (context, params) => params.isEmpty
              ? const NavBarPage(initialPage: 'mainOrderHistory')
              : const MainOrderHistoryWidget(),
        ),
        FFRoute(
          name: MainProfileWidget.routeName,
          path: MainProfileWidget.routePath,
          builder: (context, params) => params.isEmpty
              ? const NavBarPage(initialPage: 'mainProfile')
              : const MainProfileWidget(),
        ),
        FFRoute(
          name: AdminDashboardPage.routeName,
          path: AdminDashboardPage.routePath,
          builder: (context, params) {
            if (!appStateNotifier.hasAdminAccess) {
              return _adminGuardFallback(appStateNotifier);
            }
            return const AdminDashboardPage();
          },
        ),
        FFRoute(
          name: AdminPagosPage.routeName,
          path: AdminPagosPage.routePath,
          builder: (context, params) {
            if (!appStateNotifier.hasAdminAccess) {
              return _adminGuardFallback(appStateNotifier);
            }
            return params.isEmpty
                ? const NavBarPage(initialPage: 'adminPagos')
                : const AdminPagosPage();
          },
        ),
        FFRoute(
          name: AdminDespachosPage.routeName,
          path: AdminDespachosPage.routePath,
          builder: (context, params) {
            if (!appStateNotifier.hasAdminAccess) {
              return _adminGuardFallback(appStateNotifier);
            }
            return params.isEmpty
                ? const NavBarPage(initialPage: 'adminDespachos')
                : const AdminDespachosPage();
          },
        ),
        FFRoute(
          name: AdminInventarioPage.routeName,
          path: AdminInventarioPage.routePath,
          builder: (context, params) {
            if (!appStateNotifier.hasAdminAccess) {
              return _adminGuardFallback(appStateNotifier);
            }
            return params.isEmpty
                ? const NavBarPage(initialPage: 'adminInventario')
                : const AdminInventarioPage();
          },
        ),
        FFRoute(
          name: AdminAuditoriaPage.routeName,
          path: AdminAuditoriaPage.routePath,
          builder: (context, params) {
            if (!appStateNotifier.hasAdminAccess) {
              return _adminGuardFallback(appStateNotifier);
            }
            return params.isEmpty
                ? const NavBarPage(initialPage: 'adminAuditoria')
                : const AdminAuditoriaPage();
          },
        ),
        FFRoute(
          name: StoreRegisterWidget.routeName,
          path: StoreRegisterWidget.routePath,
          builder: (context, params) => const StoreRegisterWidget(),
        ),
        FFRoute(
          name: AdminIntegracionesPage.routeName,
          path: AdminIntegracionesPage.routePath,
          builder: (context, params) {
            if (!appStateNotifier.hasAdminAccess) {
              return _adminGuardFallback(appStateNotifier);
            }
            return const AdminIntegracionesPage();
          },
        ),
        FFRoute(
          name: AdministracionWidget.routeName,
          path: AdministracionWidget.routePath,
          builder: (context, params) {
            if (!appStateNotifier.hasAdminAccess) {
              return _adminGuardFallback(appStateNotifier);
            }
            return params.isEmpty
                ? const NavBarPage(initialPage: 'administracion')
                : const AdministracionWidget();
          },
        ),
        FFRoute(
          name: 'adminStore',
          path: '/adminStore',
          builder: (context, params) {
            if (!appStateNotifier.hasAdminAccess) {
              return _adminGuardFallback(appStateNotifier);
            }
            return params.isEmpty
                ? const NavBarPage(initialPage: 'administracion')
                : const AdministracionWidget();
          },
        ),
      ].map((r) => r.toRoute(appStateNotifier)).toList(),
    );

extension NavParamExtensions on Map<String, String?> {
  Map<String, String> get withoutNulls => Map.fromEntries(
        entries
            .where((e) => e.value != null)
            .map((e) => MapEntry(e.key, e.value!)),
      );
}

extension NavigationExtensions on BuildContext {
  void goNamedAuth(
    String name,
    bool mounted, {
    Map<String, String> pathParameters = const <String, String>{},
    Map<String, String> queryParameters = const <String, String>{},
    Object? extra,
    bool ignoreRedirect = false,
  }) =>
      !mounted || GoRouter.of(this).shouldRedirect(ignoreRedirect)
          ? null
          : goNamed(
              name,
              pathParameters: pathParameters,
              queryParameters: queryParameters,
              extra: extra,
            );

  void pushNamedAuth(
    String name,
    bool mounted, {
    Map<String, String> pathParameters = const <String, String>{},
    Map<String, String> queryParameters = const <String, String>{},
    Object? extra,
    bool ignoreRedirect = false,
  }) =>
      !mounted || GoRouter.of(this).shouldRedirect(ignoreRedirect)
          ? null
          : pushNamed(
              name,
              pathParameters: pathParameters,
              queryParameters: queryParameters,
              extra: extra,
            );

  void safePop() {
    // If there is only one route on the stack, navigate to the initial
    // page instead of popping.
    if (canPop()) {
      pop();
    } else {
      go('/');
    }
  }
}

extension GoRouterExtensions on GoRouter {
  AppStateNotifier get appState => AppStateNotifier.instance;
  void prepareAuthEvent([bool ignoreRedirect = false]) =>
      appState.hasRedirect() && !ignoreRedirect
          ? null
          : appState.updateNotifyOnAuthChange(false);
  bool shouldRedirect(bool ignoreRedirect) =>
      !ignoreRedirect && appState.hasRedirect();
  void clearRedirectLocation() => appState.clearRedirectLocation();
  void setRedirectLocationIfUnset(String location) =>
      appState.setRedirectLocationIfUnset(location);
}

extension _GoRouterStateExtensions on GoRouterState {
  Map<String, dynamic> get extraMap =>
      extra != null ? extra as Map<String, dynamic> : {};
  Map<String, dynamic> get allParams => <String, dynamic>{}
    ..addAll(pathParameters)
    ..addAll(uri.queryParameters)
    ..addAll(extraMap);
  TransitionInfo get transitionInfo => extraMap.containsKey(kTransitionInfoKey)
      ? extraMap[kTransitionInfoKey] as TransitionInfo
      : TransitionInfo.appDefault();
}

class FFParameters {
  FFParameters(this.state, [this.asyncParams = const {}]);

  final GoRouterState state;
  final Map<String, Future<dynamic> Function(String)> asyncParams;

  Map<String, dynamic> futureParamValues = {};

  // Parameters are empty if the params map is empty or if the only parameter
  // present is the special extra parameter reserved for the transition info.
  bool get isEmpty =>
      state.allParams.isEmpty ||
      (state.allParams.length == 1 &&
          state.extraMap.containsKey(kTransitionInfoKey));
  bool isAsyncParam(MapEntry<String, dynamic> param) =>
      asyncParams.containsKey(param.key) && param.value is String;
  bool get hasFutures => state.allParams.entries.any(isAsyncParam);
  Future<bool> completeFutures() => Future.wait(
        state.allParams.entries.where(isAsyncParam).map(
          (param) async {
            final doc = await asyncParams[param.key]!(param.value)
                .onError((_, __) => null);
            if (doc != null) {
              futureParamValues[param.key] = doc;
              return true;
            }
            return false;
          },
        ),
      ).onError((_, __) => [false]).then((v) => v.every((e) => e));

  dynamic getParam<T>(
    String paramName,
    ParamType type, {
    bool isList = false,
    StructBuilder<T>? structBuilder,
  }) {
    if (futureParamValues.containsKey(paramName)) {
      return futureParamValues[paramName];
    }
    if (!state.allParams.containsKey(paramName)) {
      return null;
    }
    final param = state.allParams[paramName];
    // Got parameter from `extras`, so just directly return it.
    if (param is! String) {
      return param;
    }
    // Return serialized value.
    return deserializeParam<T>(
      param,
      type,
      isList,
      structBuilder: structBuilder,
    );
  }
}

class FFRoute {
  const FFRoute({
    required this.name,
    required this.path,
    required this.builder,
    this.requireAuth = false,
    this.asyncParams = const {},
    this.routes = const [],
  });

  final String name;
  final String path;
  final bool requireAuth;
  final Map<String, Future<dynamic> Function(String)> asyncParams;
  final Widget Function(BuildContext, FFParameters) builder;
  final List<GoRoute> routes;

  GoRoute toRoute(AppStateNotifier appStateNotifier) => GoRoute(
        name: name,
        path: path,
        redirect: (context, state) {
          if (appStateNotifier.shouldRedirect) {
            final redirectLocation = appStateNotifier.getRedirectLocation();
            appStateNotifier.clearRedirectLocation();
            return redirectLocation;
          }

          if (requireAuth && !appStateNotifier.loggedIn) {
            appStateNotifier.setRedirectLocationIfUnset(state.uri.toString());
            return '/loginPage';
          }
          return null;
        },
        pageBuilder: (context, state) {
          fixStatusBarOniOS16AndBelow(context);
          final ffParams = FFParameters(state, asyncParams);
          final page = ffParams.hasFutures
              ? FutureBuilder(
                  future: ffParams.completeFutures(),
                  builder: (context, _) => builder(context, ffParams),
                )
              : builder(context, ffParams);
          final child = appStateNotifier.loading
              ? Center(
                  child: SizedBox(
                    width: 50.0,
                    height: 50.0,
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(
                        FlutterFlowTheme.of(context).primary,
                      ),
                    ),
                  ),
                )
              : page;

          final transitionInfo = state.transitionInfo;
          return transitionInfo.hasTransition
              ? CustomTransitionPage(
                  key: state.pageKey,
                  name: state.name,
                  child: child,
                  transitionDuration: transitionInfo.duration,
                  transitionsBuilder:
                      (context, animation, secondaryAnimation, child) =>
                          FadeTransition(
                    opacity: animation,
                    child: child,
                  ),
                )
              : MaterialPage(
                  key: state.pageKey, name: state.name, child: child);
        },
        routes: routes,
      );
}

class TransitionInfo {
  const TransitionInfo({
    required this.hasTransition,
    this.transitionType = PageTransitionType.fade,
    this.duration = const Duration(milliseconds: 300),
    this.alignment,
  });

  final bool hasTransition;
  final PageTransitionType transitionType;
  final Duration duration;
  final Alignment? alignment;

  static TransitionInfo appDefault() => const TransitionInfo(hasTransition: false);
}

class RootPageContext {
  const RootPageContext(this.isRootPage, [this.errorRoute]);
  final bool isRootPage;
  final String? errorRoute;

  static bool isInactiveRootPage(BuildContext context) {
    final rootPageContext = context.read<RootPageContext?>();
    final isRootPage = rootPageContext?.isRootPage ?? false;
    final location = GoRouterState.of(context).uri.toString();
    return isRootPage &&
        location != '/' &&
        location != rootPageContext?.errorRoute;
  }

  static Widget wrap(Widget child, {String? errorRoute}) => Provider.value(
        value: RootPageContext(true, errorRoute),
        child: child,
      );
}

extension GoRouterLocationExtension on GoRouter {
  String getCurrentLocation() {
    final RouteMatch lastMatch = routerDelegate.currentConfiguration.last;
    final RouteMatchList matchList = lastMatch is ImperativeRouteMatch
        ? lastMatch.matches
        : routerDelegate.currentConfiguration;
    return matchList.uri.toString();
  }
}