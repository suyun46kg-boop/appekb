import 'dart:async';
import 'dart:io' show File, Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '/auth/supabase_auth/auth_util.dart';
import '/backend/supabase/supabase.dart';
import '/firebase_options.dart';
import '/components/notification_permission_sheet.dart';
import '/flutter_flow/nav/nav.dart';
import 'analytics_service.dart';
import 'category_interests.dart';
import 'category_subscriptions.dart';
import 'notifications_feed.dart';

const _androidChannelId = 'ekbkyrgyzdar_default';
const _androidChannelName = 'Уведомления';
const _androidNotificationIcon = 'ic_notification';
const _lastPromptKey = 'push_permission_last_prompt';
const _promptInterval = Duration(days: 3);

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (!DefaultFirebaseOptions.isConfigured) {
    return;
  }
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

class PushNotificationService {
  PushNotificationService._();

  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static bool _bootstrapped = false;
  static bool _initialized = false;
  static bool _dialogShowing = false;

  /// Minimal Firebase boot so the native splash can dismiss quickly.
  /// Heavy work (channels, token sync) happens in [initialize].
  static Future<void> bootstrap() async {
    if (_bootstrapped || !DefaultFirebaseOptions.isConfigured || kIsWeb) {
      return;
    }

    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      _bootstrapped = true;
    } catch (e) {
      debugPrint('Firebase init failed: $e');
    }
  }

  static Future<void>? _initializing;
  static bool _listenersAttached = false;

  /// Один запуск даже при параллельных вызовах (старт приложения +
  /// запрос разрешения): иначе слушатели вешались дважды и каждый пуш
  /// показывался и открывался два раза.
  static Future<void> initialize() {
    if (_initialized || !DefaultFirebaseOptions.isConfigured || kIsWeb) {
      return Future.value();
    }
    return _initializing ??=
        _initializeOnce().whenComplete(() => _initializing = null);
  }

  static Future<void> _initializeOnce() async {
    await bootstrap();
    if (!_bootstrapped) {
      return;
    }

    // Системный запрос разрешения здесь не показываем: его вызывает
    // maybeAskPermission() после пояснения, в подходящий момент.
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
    await _setupLocalNotifications();

    if (!_listenersAttached) {
      _listenersAttached = true;
      FirebaseMessaging.onMessage.listen(_showForegroundNotification);
      FirebaseMessaging.onMessageOpenedApp
          .listen(_handleNotificationNavigation);
      FirebaseMessaging.instance.onTokenRefresh.listen((_) {
        syncDeviceToken();
      });

      SupaFlow.client.auth.onAuthStateChange.listen((_) async {
        await syncDeviceToken();
      });
    }

    _initialized = true;
    // Не держим запуск и запрос разрешения на сети — токен уйдёт в фоне.
    unawaited(syncDeviceToken());
    await _handleInitialMessage();
  }

  /// Перед выходом из аккаунта: отвязываем токен, пока сессия ещё жива.
  /// После выхода (anon) правила базы уже не дают обновить эту строку —
  /// токен навсегда оставался за прошлым аккаунтом: пуши шли не тому,
  /// а подписки на категории переставали синхронизироваться.
  static Future<void> unlinkDeviceToken() async {
    if (!_initialized || currentUserUid.isEmpty) return;
    try {
      final token =
          await _messaging.getToken().timeout(const Duration(seconds: 5));
      if (token == null || token.isEmpty) return;
      await SupaFlow.client
          .from('device_tokens')
          .update({
            'user_id': null,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('fcm_token', token)
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('Failed to unlink push token: $e');
    }
  }

  static Future<void>? _syncing;
  static bool _syncAgain = false;

  /// Отправки идут по одной: при быстрых переключениях категорий более
  /// ранний запрос мог дойти последним и вернуть старый выбор. Вызовы во
  /// время отправки сливаются в одну повторную — со свежими данными.
  static Future<void> syncDeviceToken() {
    if (!_initialized) {
      return Future.value();
    }
    final running = _syncing;
    if (running != null) {
      _syncAgain = true;
      return running;
    }
    return _syncing = _syncLoop();
  }

  static Future<void> _syncLoop() async {
    try {
      do {
        _syncAgain = false;
        // Зависшая сеть не должна блокировать следующие отправки.
        await _syncDeviceTokenOnce()
            .timeout(const Duration(seconds: 20), onTimeout: () {});
      } while (_syncAgain);
    } finally {
      _syncing = null;
    }
  }

  static Future<void> _syncDeviceTokenOnce() async {
    try {
      final token = await _messaging.getToken();
      if (token == null || token.isEmpty) {
        return;
      }

      final platform = Platform.isIOS ? 'ios' : 'android';
      final userId = currentUserUid.isEmpty ? null : currentUserUid;
      // Permanent bell + temporary 3-day interests (search / engagement).
      final categoryIds = {
        ...await CategorySubscriptions.load(),
        ...await CategoryInterests.activeIds(),
      }.toList()
        ..sort();
      final row = {
        'user_id': userId,
        'fcm_token': token,
        'platform': platform,
        'category_ids': categoryIds,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

      try {
        await SupaFlow.client
            .from('device_tokens')
            .upsert(row, onConflict: 'fcm_token');
      } on PostgrestException catch (e) {
        // category_push.sql not applied yet — still keep the token itself.
        if (e.code != 'PGRST204') rethrow;
        row.remove('category_ids');
        await SupaFlow.client
            .from('device_tokens')
            .upsert(row, onConflict: 'fcm_token');
      }
    } catch (e) {
      debugPrint('Failed to sync push token: $e');
    }
  }

  /// True once the OS has notification permission — then we stop prompting.
  static Future<bool> isPermissionGranted() async {
    if (kIsWeb) {
      return false;
    }
    try {
      if (Platform.isAndroid) {
        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        return await androidPlugin?.areNotificationsEnabled() ?? false;
      }
      if (!_bootstrapped) {
        return false;
      }
      final settings = await _messaging.getNotificationSettings();
      return settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (e) {
      debugPrint('Failed to read push permission: $e');
      return false;
    }
  }

  /// Whether the pre-permission sheet may be shown now (at most once per
  /// [_promptInterval]), so we don't nag on every launch.
  static Future<bool> _canPromptNow() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getInt(_lastPromptKey);
      if (last == null) {
        return true;
      }
      final elapsed = DateTime.now()
          .difference(DateTime.fromMillisecondsSinceEpoch(last));
      return elapsed >= _promptInterval;
    } catch (_) {
      return true;
    }
  }

  /// Welcome уже показал системный запрос — не спрашивать снова через 15 с.
  static Future<void> markPermissionPrompted() => _markPrompted();

  static Future<void> _markPrompted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        _lastPromptKey,
        DateTime.now().millisecondsSinceEpoch,
      );
    } catch (_) {}
  }

  /// True while the user is still on the first-run welcome screen.
  static bool isOnWelcome(BuildContext context) {
    try {
      final path =
          GoRouter.of(context).routerDelegate.currentConfiguration.uri.path;
      return path == '/welcome';
    } catch (_) {
      return false;
    }
  }

  /// Explains why notifications are needed, then shows the system prompt.
  /// Asks again at most once per [_promptInterval] until permission is granted.
  static Future<void> maybeAskPermission(BuildContext context) async {
    if (!_initialized) {
      await initialize();
    }
    if (!_initialized || !context.mounted || _dialogShowing) {
      return;
    }

    try {
      if (await isPermissionGranted()) {
        await syncDeviceToken();
        return;
      }

      if (!context.mounted || isOnWelcome(context)) {
        return;
      }
      if (!await _canPromptNow() || !context.mounted) {
        return;
      }

      _dialogShowing = true;
      await _markPrompted();
      if (!context.mounted) {
        return;
      }
      final allow = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: 0.45),
        builder: (_) => const NotificationPermissionSheet(),
      );

      if (allow != true || !context.mounted) {
        return;
      }

      await requestPermission();
    } catch (e) {
      debugPrint('Push permission request failed: $e');
    } finally {
      _dialogShowing = false;
    }
  }

  /// Shows the system permission prompt and registers the device token if
  /// the user allows notifications. Returns whether notifications are on.
  /// With [openSettings] false an earlier iOS denial is left alone.
  static Future<bool> requestPermission({bool openSettings = true}) async {
    if (!_initialized) {
      await initialize();
    }
    if (!_initialized) {
      return false;
    }

    try {
      if (Platform.isAndroid) {
        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.requestNotificationsPermission();
      } else if ((await _messaging.getNotificationSettings())
              .authorizationStatus ==
          AuthorizationStatus.denied) {
        // iOS shows the system prompt only once — after a denial the only
        // way back is the app's page in Settings.
        if (openSettings) await launchUrl(Uri.parse('app-settings:'));
        return false;
      } else {
        await _messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
      }

      final granted = await isPermissionGranted();
      if (granted) {
        // В фоне: экран не ждёт Firebase и сервер (на слабом LTE это секунды).
        unawaited(syncDeviceToken());
      }
      return granted;
    } catch (e) {
      debugPrint('Push permission request failed: $e');
      return false;
    }
  }

  static const _settingsChannel = MethodChannel('ekbkyrgyzdar/settings');

  /// Кнопка «Включить»: системный запрос, а если система его больше не
  /// показывает (раньше отказали) — страница уведомлений в настройках.
  static Future<bool> enableNotifications() async {
    await initialize();
    final asked = Stopwatch()..start();
    final granted = await requestPermission();
    // Мгновенный отказ — окно не показали. Если человек сам нажал
    // «Не разрешать», в настройки не уводим.
    if (!granted &&
        !kIsWeb &&
        Platform.isAndroid &&
        asked.elapsedMilliseconds < 500) {
      try {
        await _settingsChannel.invokeMethod<void>('openNotificationSettings');
      } catch (e) {
        debugPrint('Failed to open notification settings: $e');
      }
    }
    return granted;
  }

  static Future<void> _setupLocalNotifications() async {
    const androidSettings =
        AndroidInitializationSettings(_androidNotificationIcon);
    const iosSettings = DarwinInitializationSettings();
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) {
        _handlePayloadNavigation(response.payload);
      },
    );

    if (Platform.isAndroid) {
      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(
            const AndroidNotificationChannel(
              _androidChannelId,
              _androidChannelName,
              description: 'Новости и сообщения приложения',
              importance: Importance.high,
            ),
          );
    }
  }

  static Future<void> _showForegroundNotification(RemoteMessage message) async {
    // Точка на колокольчике и открытая лента обновляются сразу.
    unawaited(NotificationsFeed.refresh(force: true));
    final notification = message.notification;
    // На iOS баннер в открытом приложении показывает сама система
    // (setForegroundNotificationPresentationOptions), иначе будет дубль.
    if (notification == null || Platform.isIOS) {
      return;
    }

    final imageUrl = notification.android?.imageUrl ??
        notification.apple?.imageUrl ??
        message.data['image_url'];
    final payload = _encodePayload(message.data);
    final androidDetails = await _buildAndroidNotificationDetails(imageUrl);

    await _localNotifications.show(
      notification.hashCode,
      notification.title,
      notification.body,
      NotificationDetails(
        android: androidDetails,
        iOS: DarwinNotificationDetails(
          attachments: imageUrl != null && imageUrl.isNotEmpty
              ? [DarwinNotificationAttachment(imageUrl)]
              : null,
        ),
      ),
      payload: payload,
    );
  }

  static Future<AndroidNotificationDetails> _buildAndroidNotificationDetails(
    String? imageUrl,
  ) async {
    const baseDetails = AndroidNotificationDetails(
      _androidChannelId,
      _androidChannelName,
      channelDescription: 'Новости и сообщения приложения',
      importance: Importance.high,
      priority: Priority.high,
      icon: _androidNotificationIcon,
    );

    if (imageUrl == null || imageUrl.isEmpty || kIsWeb) {
      return baseDetails;
    }

    try {
      final imagePath = await _downloadImage(imageUrl);
      if (imagePath == null) {
        return baseDetails;
      }

      return AndroidNotificationDetails(
        _androidChannelId,
        _androidChannelName,
        channelDescription: 'Новости и сообщения приложения',
        importance: Importance.high,
        priority: Priority.high,
        icon: _androidNotificationIcon,
        styleInformation: BigPictureStyleInformation(
          FilePathAndroidBitmap(imagePath),
          largeIcon: FilePathAndroidBitmap(imagePath),
        ),
      );
    } catch (e) {
      debugPrint('Failed to load notification image: $e');
      return baseDetails;
    }
  }

  static Future<String?> _downloadImage(String imageUrl) async {
    // Без таймаута пуш с картинкой на плохой сети мог не появиться вовсе.
    final response = await http
        .get(Uri.parse(imageUrl))
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      return null;
    }

    final extension = imageUrl.contains('.png') ? 'png' : 'jpg';
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}/push_${DateTime.now().millisecondsSinceEpoch}.$extension',
    );
    await file.writeAsBytes(response.bodyBytes);
    return file.path;
  }

  static Future<void> _handleInitialMessage() async {
    final message = await _messaging.getInitialMessage();
    if (message != null) {
      _handleNotificationNavigation(message);
      return;
    }
    // Тап по уведомлению, которое показали мы сами (пуш пришёл в открытое
    // приложение), после того как система выгрузила приложение.
    try {
      final details =
          await _localNotifications.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp ?? false) {
        _handlePayloadNavigation(details!.notificationResponse?.payload);
      }
    } catch (e) {
      debugPrint('Local notification launch details failed: $e');
    }
  }

  static void _handleNotificationNavigation(RemoteMessage message) {
    _handlePayloadNavigation(_encodePayload(message.data));
  }

  static void _handlePayloadNavigation(String? payload) {
    if (payload == null || payload.isEmpty) {
      return;
    }

    final data = Uri.splitQueryString(payload);
    final route = data['route'];
    AnalyticsService.track('push_open', {
      if (route != null && route.isNotEmpty)
        'route': route.length > 80 ? route.substring(0, 80) : route,
      if ((data['type'] ?? '').isNotEmpty) 'type': data['type'],
    });
    if (route == null || route.isEmpty) {
      return;
    }

    final uri = Uri.tryParse(route);
    final isExternalUrl = uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
    if (isExternalUrl) {
      launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }

    final context = appNavigatorKey.currentContext;
    if (context == null || !context.mounted) {
      return;
    }

    final target = normalizeRoute(route);
    try {
      // Объявление — поверх текущего экрана: «Назад» вернёт туда, где был
      // человек, а незаконченная форма объявления не пропадёт.
      if (target.startsWith('/pagpage')) {
        context.push(withPushSource(target));
      } else {
        context.go(target);
      }
    } catch (e) {
      debugPrint('Push navigation failed for "$target": $e');
    }
  }

  /// Маршрут из рассылки могли ввести без «/» в начале.
  @visibleForTesting
  static String normalizeRoute(String route) =>
      route.startsWith('/') ? route : '/$route';

  /// Помечает объявление как открытое из пуша (для аналитики).
  @visibleForTesting
  static String withPushSource(String target) {
    final uri = Uri.tryParse(target);
    if (uri == null) return target;
    return uri.replace(
      queryParameters: {...uri.queryParameters, 'src': 'push'},
    ).toString();
  }

  static String _encodePayload(Map<String, dynamic> data) {
    return data.entries
        .map((entry) =>
            '${Uri.encodeComponent(entry.key)}=${Uri.encodeComponent('${entry.value}')}')
        .join('&');
  }
}
