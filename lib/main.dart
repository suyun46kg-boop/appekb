import 'dart:async';

import 'package:provider/provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'auth/supabase_auth/supabase_user_provider.dart';
import 'auth/supabase_auth/auth_util.dart';

import '/backend/supabase/supabase.dart';
import '/flutter_flow/flutter_flow_theme.dart';
import 'flutter_flow/flutter_flow_util.dart';
import 'flutter_flow/internationalization.dart';
import 'index.dart';
import 'components/app_update_widgets.dart';
import 'components/ekb_bottom_nav.dart';
import 'components/ekb_navigation_rail.dart';
import 'services/analytics_service.dart';
import 'services/app_update_service.dart';
import 'services/crash_reporting.dart';
import 'services/feed_cache.dart';
import 'services/notifications_feed.dart';
import 'services/push_notification_service.dart';
import 'theme/ekb_breakpoints.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb) {
    GoRouter.optionURLReflectsImperativeAPIs = true;
    usePathUrlStrategy();
  }

  // Parallel critical boot — don't hold the native splash on push/token sync.
  await Future.wait([
    _safeInit('localizations', FFLocalizations.initialize),
    _safeInit('supabase', SupaFlow.initialize),
    _safeInit('theme', FlutterFlowTheme.initialize),
    _safeInit('push-bootstrap', PushNotificationService.bootstrap),
    _safeInit('feed-cache', FeedCache.load),
    _safeInit('analytics', AnalyticsService.bootstrap),
  ]);
  // После push-bootstrap: Firebase уже запущен.
  await _safeInit('crash-reporting', CrashReporting.initialize);

  final appState = FFAppState();
  await appState.initializePersistedState();

  runApp(ChangeNotifierProvider(
    create: (context) => appState,
    child: const MyApp(),
  ));
}

Future<void> _safeInit(String name, Future<void> Function() init) async {
  try {
    await init();
  } catch (e, stack) {
    debugPrint('$name init failed: $e\n$stack');
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  State<MyApp> createState() => MyAppState();

  static MyAppState of(BuildContext context) =>
      context.findAncestorStateOfType<MyAppState>()!;
}

class MyAppState extends State<MyApp> with WidgetsBindingObserver {
  // Кыргызский по умолчанию, пока пользователь сам не выбрал язык.
  Locale? _locale = FFLocalizations.getStoredLocale() ?? const Locale('ky');

  late AppStateNotifier _appStateNotifier;
  late GoRouter _router;
  Timer? _permissionTimer;
  String getRoute([RouteMatch? routeMatch]) {
    final RouteMatch lastMatch =
        routeMatch ?? _router.routerDelegate.currentConfiguration.last;
    final RouteMatchList matchList = lastMatch is ImperativeRouteMatch
        ? lastMatch.matches
        : _router.routerDelegate.currentConfiguration;
    return matchList.uri.path;
  }

  List<String> getRouteStack() =>
      _router.routerDelegate.currentConfiguration.matches
          .map((e) => getRoute(e))
          .toList();
  late Stream<BaseAuthUser> userStream;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _appStateNotifier = AppStateNotifier.instance;
    currentUser = EkbkyrgyzdarSupabaseUser(SupaFlow.client.auth.currentUser);
    _appStateNotifier.update(currentUser!);
    _appStateNotifier.stopShowingSplashImage();
    _router = createRouter(_appStateNotifier);
    userStream = ekbkyrgyzdarSupabaseUserStream()
      ..listen((user) {
        _appStateNotifier.update(user);
      });
    jwtTokenStream.listen((_) {});
    // Channels + FCM token after first frame — keeps splash short.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _safeInit('push', PushNotificationService.initialize);
      AnalyticsService.trackAppOpen();
    });
    _initializeApp();
    _schedulePermissionPrompt();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _permissionTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _schedulePermissionPrompt();
      unawaited(NotificationsFeed.refresh());
    } else if (state == AppLifecycleState.paused) {
      _permissionTimer?.cancel();
    }
  }

  /// After 15s on a visit, offer notifications (the service throttles repeats).
  void _schedulePermissionPrompt() {
    _permissionTimer?.cancel();
    _permissionTimer = Timer(const Duration(seconds: 15), _tryAskPermission);
  }

  Future<void> _tryAskPermission() async {
    if (!mounted) {
      return;
    }

    final context = appNavigatorKey.currentContext;
    if (context == null || !context.mounted) {
      return;
    }

    // Don't interrupt first-run welcome — retry shortly after they finish.
    if (PushNotificationService.isOnWelcome(context)) {
      _permissionTimer?.cancel();
      _permissionTimer =
          Timer(const Duration(seconds: 3), _tryAskPermission);
      return;
    }

    await PushNotificationService.maybeAskPermission(context);
  }

  Future<void> _initializeApp() async {
    final result = await AppUpdateService.checkUpdate();

    if (!mounted) {
      return;
    }

    if (result != null && result.forceUpdate) {
      _appStateNotifier.setForceUpdate(result);
      return;
    }

    if (result != null && result.softUpdate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final context = appNavigatorKey.currentContext;
        if (context != null && context.mounted) {
          AppUpdateDialog.showSoft(context, result);
        }
      });
    }
  }

  void setLocale(String language) {
    safeSetState(() => _locale = createLocale(language));
  }

  void setThemeMode(ThemeMode mode) {}

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'EKBKG',
      localizationsDelegates: const [
        FFLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        FallbackMaterialLocalizationDelegate(),
        FallbackCupertinoLocalizationDelegate(),
      ],
      locale: _locale,
      supportedLocales: const [
        Locale('ky'),
        Locale('ru'),
      ],
      theme: ThemeData(
        brightness: Brightness.light,
        useMaterial3: false,
        fontFamily: 'Inter',
      ),
      themeMode: ThemeMode.light,
      routerConfig: _router,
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
  NavBarPageState createState() => NavBarPageState();
}

/// The State class that goes with NavBarPage.
class NavBarPageState extends State<NavBarPage> {
  String _currentPageName = 'dbdd';
  Widget? _currentPage;
  final Map<int, Widget> _tabCache = {};

  /// Вкладки, которые уже открывали: они остаются живыми (IndexedStack) —
  /// лента не сбрасывается наверх и не грузится заново при переключении.
  final Set<int> _visitedTabs = {};

  /// «Нравится» пересоздаём при каждом открытии: лайки меняются на других
  /// экранах.
  int _favoritesGeneration = 0;

  static const _tabKeys = ['dbdd', 'searchpage22', 'favorites', 'Profile'];

  @override
  void initState() {
    super.initState();
    final requested = widget.initialPage;
    if (requested != null && requested.isNotEmpty) {
      _currentPageName = requested;
    }
    _currentPage = widget.page;
    // Точка на колокольчике; сама лента не обновляется чаще раза в 2 минуты.
    unawaited(NotificationsFeed.refresh());
  }

  Widget _createTab(int index) {
    switch (index) {
      case 0:
        return const DbddWidget();
      case 1:
        return const Searchpage22Widget();
      case 2:
        return const FavoritesWidget();
      case 3:
        return const ProfileWidget();
      default:
        return const DbddWidget();
    }
  }

  Widget _tabBody(int currentIndex) {
    return _tabCache.putIfAbsent(currentIndex, () => _createTab(currentIndex));
  }

  /// Все открытые вкладки в одном IndexedStack. Скрытые не рисуются, их
  /// анимации на паузе (TickerMode), но состояние — прокрутка, загруженные
  /// страницы, текст поиска — сохраняется.
  Widget _tabsStack(int currentIndex) {
    _visitedTabs.add(currentIndex);
    // Сменился аккаунт (выход/вход без смены маршрута) — вкладки создаются
    // заново, чтобы история поиска и данные прошлого аккаунта не достались
    // следующему человеку.
    final uid = currentUserUid;
    return IndexedStack(
      index: currentIndex,
      children: [
        for (var i = 0; i < _tabKeys.length; i++)
          if (_visitedTabs.contains(i))
            TickerMode(
              enabled: i == currentIndex,
              // Скрытые вкладки не участвуют в Hero-анимациях: иначе фото
              // «вылетало» из невидимой главной при открытии объявления
              // из «Найти».
              child: HeroMode(
                enabled: i == currentIndex,
                child: KeyedSubtree(
                  key: i == 2
                      ? ValueKey('favorites-$_favoritesGeneration-$uid')
                      : ValueKey('tab-$i-$uid'),
                  child: _tabBody(i),
                ),
              ),
            )
          else
            const SizedBox.shrink(),
      ],
    );
  }

  Future<void> _switchTab(int index) async {
    // На заполненной форме объявления вкладку молча не подменяем — иначе
    // текст и фото пропадали. Идём через «назад»: форма спросит
    // «Выйти без сохранения?». Пустую форму просто закрываем вкладкой.
    if (_currentPage is CreateListingPageCopyWidget &&
        ModalRoute.of(context)?.popDisposition == RoutePopDisposition.doNotPop) {
      await Navigator.of(context).maybePop();
      return;
    }
    HapticFeedback.selectionClick();
    // Нажали на уже открытую «Главную» — наверх или обновить ленту.
    if (index == 0 &&
        _currentPage == null &&
        _tabKeys.indexOf(_currentPageName) == 0) {
      DbddWidget.reselect.value++;
      return;
    }
    // Клавиатура поиска не должна оставаться открытой на другой вкладке.
    FocusManager.instance.primaryFocus?.unfocus();
    // Избранное может измениться на других страницах; пересобираем его
    // заново при каждом открытии, а не берём устаревший кэш.
    if (index == 2) {
      _tabCache.remove(2);
      _favoritesGeneration++;
    }
    safeSetState(() {
      _currentPage = null;
      _currentPageName = _tabKeys[index];
    });
  }

  /// Переключить вкладку снаружи (например, пункт «Нравится» в профиле) —
  /// так же, как нижняя панель, без сброса остальных вкладок.
  Future<void> openTab(int index) => _switchTab(index);

  void _openCreateListingFlow(BuildContext context) {
    // Форма уже открыта — вторую поверх не открываем.
    if (_currentPage is CreateListingPageCopyWidget) return;
    if (currentUserUid.isNotEmpty) {
      context.pushNamed(CreateListingPageCopyWidget.routeName);
    } else {
      context.pushNamed(RegistrasiaWidget.routeName);
    }
  }

  /// Экран уведомлений открывается поверх, поэтому текущая вкладка и
  /// незаконченная форма объявления сохраняются. Поиск — со строки на главной.
  void _openNotifications(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    context.pushNamed(NotificationsWidget.routeName);
  }

  Widget _withDot(Widget Function(bool hasNew) build) =>
      ValueListenableBuilder<bool>(
        valueListenable: NotificationsFeed.hasNew,
        builder: (_, hasNew, __) => build(hasNew),
      );

  Widget _buildBottomNav(BuildContext context, int currentIndex) {
    return _withDot((hasNew) => EkbBottomNavBar(
      currentIndex: currentIndex,
      homeLabel: FFLocalizations.of(context).getText('528yx56i' /* Главная */),
      notificationsLabel: FFLocalizations.of(context)
          .getVariableText(ruText: 'Уведомления', kyText: 'Билдирмелер'),
      createLabel: FFLocalizations.of(context).getText('c5j5d6pi' /* Объявление */),
      listingsLabel: FFLocalizations.of(context).getText('favnavlbl' /* Нравится */),
      profileLabel: FFLocalizations.of(context).getText('wg3pzmio' /* Профиль */),
      onHomeTap: () => _switchTab(0),
      onNotificationsTap: () => _openNotifications(context),
      onCreateTap: () => _openCreateListingFlow(context),
      onListingsTap: () => _switchTab(2),
      onProfileTap: () => _switchTab(3),
      notificationsDot: hasNew,
    ));
  }

  Widget _buildNavigationRail(BuildContext context, int currentIndex) {
    return _withDot((hasNew) => EkbNavigationRail(
      currentIndex: currentIndex,
      homeLabel: FFLocalizations.of(context).getText('528yx56i' /* Главная */),
      notificationsLabel: FFLocalizations.of(context)
          .getVariableText(ruText: 'Уведомления', kyText: 'Билдирмелер'),
      createLabel: FFLocalizations.of(context).getText('c5j5d6pi' /* Объявление */),
      listingsLabel: FFLocalizations.of(context).getText('favnavlbl' /* Нравится */),
      profileLabel: FFLocalizations.of(context).getText('wg3pzmio' /* Профиль */),
      onHomeTap: () => _switchTab(0),
      onNotificationsTap: () => _openNotifications(context),
      onCreateTap: () => _openCreateListingFlow(context),
      onListingsTap: () => _switchTab(2),
      onProfileTap: () => _switchTab(3),
      notificationsDot: hasNew,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = _tabKeys.indexOf(_currentPageName);

    final MediaQueryData queryData = MediaQuery.of(context);
    final bodyChild = _currentPage ??
        _tabsStack(currentIndex.clamp(0, _tabKeys.length - 1));

    return LayoutBuilder(
      builder: (context, constraints) {
        final isTablet = EkbBreakpoints.isTabletWidth(constraints.maxWidth);

        if (isTablet) {
          return Scaffold(
            resizeToAvoidBottomInset: !widget.disableResizeToAvoidBottomInset,
            body: Row(
              children: [
                _buildNavigationRail(context, currentIndex),
                Expanded(child: bodyChild),
              ],
            ),
          );
        }

        return Scaffold(
          resizeToAvoidBottomInset: !widget.disableResizeToAvoidBottomInset,
          body: MediaQuery(
              data: queryData
                  .removeViewInsets(removeBottom: true)
                  .removeViewPadding(removeBottom: true),
              child: bodyChild),
          extendBody: false,
          bottomNavigationBar: _buildBottomNav(context, currentIndex),
        );
      },
    );
  }
}
