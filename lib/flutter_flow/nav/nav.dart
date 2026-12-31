import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';


import '/auth/supabase_auth/auth_util.dart';

import '/main.dart';
import '/flutter_flow/flutter_flow_util.dart';

import '/index.dart';
import '/components/app_update_widgets.dart';
import '/services/app_update_service.dart';
import '/sabr_ai/sabr_engine.dart' show kSabrAiEnabled;

export 'package:go_router/go_router.dart';
export 'serialization_util.dart';

const kTransitionInfoKey = '__transition_info__';

GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

class AppStateNotifier extends ChangeNotifier {
  AppStateNotifier._();

  static AppStateNotifier? _instance;
  static AppStateNotifier get instance => _instance ??= AppStateNotifier._();

  BaseAuthUser? initialUser;
  BaseAuthUser? user;
  bool showSplashImage = true;
  String? _redirectLocation;
  AppUpdateCheckResult? forceUpdateInfo;

  /// Determines whether the app will refresh and build again when a sign
  /// in or sign out happens. This is useful when the app is launched or
  /// on an unexpected logout. However, this must be turned off when we
  /// intend to sign in/out and then navigate or perform any actions after.
  /// Otherwise, this will trigger a refresh and interrupt the action(s).
  bool notifyOnAuthChange = true;

  bool get loading => user == null || showSplashImage;
  bool get requiresForceUpdate => forceUpdateInfo != null;
  bool get loggedIn => user?.loggedIn ?? false;
  bool get initiallyLoggedIn => initialUser?.loggedIn ?? false;
  bool get shouldRedirect => loggedIn && _redirectLocation != null;

  String getRedirectLocation() => _redirectLocation!;
  bool hasRedirect() => _redirectLocation != null;
  void setRedirectLocationIfUnset(String loc) => _redirectLocation ??= loc;
  void clearRedirectLocation() => _redirectLocation = null;

  /// Mark as not needing to notify on a sign in / out when we intend
  /// to perform subsequent actions (such as navigation) afterwards.
  void updateNotifyOnAuthChange(bool notify) => notifyOnAuthChange = notify;

  void update(BaseAuthUser newUser) {
    final shouldUpdate =
        user?.uid == null || newUser.uid == null || user?.uid != newUser.uid;
    initialUser ??= newUser;
    user = newUser;
    // Refresh the app on auth change unless explicitly marked otherwise.
    // No need to update unless the user has changed.
    if (notifyOnAuthChange && shouldUpdate) {
      notifyListeners();
    }
    // Once again mark the notifier as needing to update on auth change
    // (in order to catch sign in / out events).
    updateNotifyOnAuthChange(true);
  }

  void stopShowingSplashImage() {
    showSplashImage = false;
    notifyListeners();
  }

  void setForceUpdate(AppUpdateCheckResult result) {
    forceUpdateInfo = result;
    notifyListeners();
  }
}

GoRouter createRouter(AppStateNotifier appStateNotifier) => GoRouter(
      initialLocation:
          FFAppState().hasSeenWelcome ? '/' : WelcomeWidget.routePath,
      // В релизе маршруты (с названием и ценой в параметрах) не логируем.
      debugLogDiagnostics: kDebugMode,
      refreshListenable: appStateNotifier,
      navigatorKey: appNavigatorKey,
      errorBuilder: (context, state) => const NavBarPage(),
      routes: [
        FFRoute(
          name: '_initialize',
          path: '/',
          builder: (context, _) => const NavBarPage(),
        ),
        FFRoute(
          name: WelcomeWidget.routeName,
          path: WelcomeWidget.routePath,
          builder: (context, _) => const WelcomeWidget(),
        ),
        FFRoute(
            name: AvtoryzasiaWidget.routeName,
            path: AvtoryzasiaWidget.routePath,
            builder: (context, params) => const NavBarPage(
                  initialPage: '',
                  page: AvtoryzasiaWidget(),
                )),
        FFRoute(
            name: RegistrasiaWidget.routeName,
            path: RegistrasiaWidget.routePath,
            builder: (context, params) => const NavBarPage(
                  initialPage: '',
                  page: RegistrasiaWidget(),
                )),
        FFRoute(
            name: Searchpage22Widget.routeName,
            path: Searchpage22Widget.routePath,
            builder: (context, params) => params.isEmpty
                ? const NavBarPage(initialPage: 'searchpage22')
                : const NavBarPage(
                    initialPage: 'searchpage22',
                    page: Searchpage22Widget(),
                  )),
        FFRoute(
            name: SabrAiWidget.routeName,
            path: SabrAiWidget.routePath,
            builder: (context, params) => kSabrAiEnabled
                ? const SabrAiWidget()
                : const NavBarPage()),
        FFRoute(
            name: CreateListingPageCopyWidget.routeName,
            path: CreateListingPageCopyWidget.routePath,
            builder: (context, params) => NavBarPage(
                  initialPage: '',
                  page: CreateListingPageCopyWidget(
                    editListingId: params.getParam(
                      'editListingId',
                      ParamType.String,
                    ),
                  ),
                )),
        FFRoute(
            name: TovarypocategoyWidget.routeName,
            path: TovarypocategoyWidget.routePath,
            builder: (context, params) => NavBarPage(
                  initialPage: '',
                  page: TovarypocategoyWidget(
                    paramcatid: params.getParam(
                      'paramcatid',
                      ParamType.int,
                    ),
                  ),
                )),
        FFRoute(
          name: PublishedWidget.routeName,
          path: PublishedWidget.routePath,
          builder: (context, params) => PublishedWidget(
            listingId: params.getParam('listingId', ParamType.String),
            title: params.getParam('title', ParamType.String),
            price: params.getParam('price', ParamType.String),
            category: params.getParam('category', ParamType.String),
            categoryId: params.getParam('categoryId', ParamType.int),
          ),
        ),
        FFRoute(
            name: PagpageWidget.routeName,
            path: PagpageWidget.routePath,
            builder: (context, params) => NavBarPage(
                  initialPage: '',
                  page: PagpageWidget(
                    idproductpage: params.getParam(
                      'idproductpage',
                      ParamType.String,
                    ),
                    previewImg: params.getParam(
                      'previewImg',
                      ParamType.String,
                    ),
                    previewTitle: params.getParam(
                      'previewTitle',
                      ParamType.String,
                    ),
                    previewPrice: params.getParam(
                      'previewPrice',
                      ParamType.String,
                    ),
                    source: params.getParam('src', ParamType.String),
                  ),
                )),
        // Ссылка «Поделиться»: ekbkyrgyz.site/l/<id> (и схема приложения
        // ekbkyrgyzdar://ekbkyrgyzdar.com/l/<id>) открывает объявление.
        FFRoute(
            name: 'listingShareLink',
            path: '/l/:id',
            builder: (context, params) => NavBarPage(
                  initialPage: '',
                  page: PagpageWidget(
                    idproductpage: params.getParam('id', ParamType.String),
                    source: 'link',
                  ),
                )),
        FFRoute(
            name: ProfileWidget.routeName,
            path: ProfileWidget.routePath,
            builder: (context, params) => params.isEmpty
                ? const NavBarPage(initialPage: 'Profile')
                : const NavBarPage(
                    initialPage: 'Profile',
                    page: ProfileWidget(),
                  )),
        FFRoute(
            name: DbddWidget.routeName,
            path: DbddWidget.routePath,
            builder: (context, params) => params.isEmpty
                ? const NavBarPage(initialPage: 'dbdd')
                : const NavBarPage(
                    initialPage: 'dbdd',
                    page: DbddWidget(),
                  )),
        FFRoute(
            name: NotificationsWidget.routeName,
            path: NotificationsWidget.routePath,
            builder: (context, params) => const NotificationsWidget(),
        ),
        FFRoute(
            name: NotificationSettingsWidget.routeName,
            path: NotificationSettingsWidget.routePath,
            builder: (context, params) => const NotificationSettingsWidget(),
        ),
        FFRoute(
            name: PolitpageWidget.routeName,
            path: PolitpageWidget.routePath,
            builder: (context, params) => const PolitpageWidget(),
        ),
        FFRoute(
            name: AboutWidget.routeName,
            path: AboutWidget.routePath,
            builder: (context, params) => const AboutWidget(),
        ),
        FFRoute(
            name: MylistingWidget.routeName,
            path: MylistingWidget.routePath,
            builder: (context, params) {
              if (currentUserUid.isEmpty) {
                return const NavBarPage(
                  initialPage: '',
                  page: RegistrasiaWidget(),
                );
              }
              return NavBarPage(
                initialPage: '',
                page: MylistingWidget(
                  mylisid: params.getParam(
                        'mylisid',
                        ParamType.String,
                      ) ??
                      currentUserUid,
                ),
              );
            }),
        FFRoute(
            name: FavoritesWidget.routeName,
            path: FavoritesWidget.routePath,
            builder: (context, params) => params.isEmpty
                ? const NavBarPage(initialPage: 'favorites')
                : const NavBarPage(
                    initialPage: 'favorites',
                    page: FavoritesWidget(),
                  ))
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
      appState.updateNotifyOnAuthChange(false);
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
            return '/dbdd';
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
          final child = appStateNotifier.requiresForceUpdate
              ? AppForceUpdateScreen(
                  result: appStateNotifier.forceUpdateInfo!,
                )
              : appStateNotifier.loading
              ? const _LaunchSplash()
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
                          PageTransition(
                    type: transitionInfo.transitionType,
                    duration: transitionInfo.duration,
                    reverseDuration: transitionInfo.duration,
                    alignment: transitionInfo.alignment,
                    child: child,
                  ).buildTransitions(
                    context,
                    animation,
                    secondaryAnimation,
                    child,
                  ),
                )
              : MaterialPage(
                  key: state.pageKey, name: state.name, child: child);
        },
        routes: routes,
      );
}

/// Plain white placeholder while auth/router settle — matches native splash.
class _LaunchSplash extends StatelessWidget {
  const _LaunchSplash();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(color: Colors.white);
  }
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
