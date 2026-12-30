import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '/auth/supabase_auth/auth_util.dart';
import '/backend/supabase/supabase.dart';
import '/flutter_flow/flutter_flow_util.dart';

/// Лёгкая продуктовая аналитика в Supabase (`analytics_events`).
///
/// Без рекламных SDK / IDFA / Advertising ID. Таблицы нет или сеть упала —
/// события тихо пропускаются, приложение не ломается.
abstract final class AnalyticsService {
  static const _deviceIdKey = 'analytics_device_id_v1';

  /// Разрешённые имена (совпадают с тем, что пишем из UI).
  static const allowedEvents = <String>{
    'app_open',
    'listing_view',
    'listing_create_start',
    'listing_create_success',
    'listing_create_error',
    'listing_create_exit',
    'auth_start',
    'auth_password_step',
    'auth_success',
    'auth_error',
    'shop_view',
    'search',
    'contact_tap',
    'share_tap',
    'push_open',
    'sabr_ai_down',
  };

  static String? _deviceId;
  static String _appVersion = '';
  static String _platform = 'unknown';
  static bool _ready = false;
  static bool _appOpenSent = false;
  static final Set<String> _viewedListings = <String>{};

  /// Подготовить device_id / версию. Можно звать параллельно с boot.
  static Future<void> bootstrap() async {
    if (_ready || kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      var id = prefs.getString(_deviceIdKey)?.trim() ?? '';
      if (id.length < 8) {
        id = const Uuid().v4();
        await prefs.setString(_deviceIdKey, id);
      }
      _deviceId = id;

      try {
        final info = await PackageInfo.fromPlatform();
        _appVersion = info.version;
      } catch (_) {
        _appVersion = '';
      }

      _platform = isiOS
          ? 'ios'
          : isAndroid
              ? 'android'
              : 'unknown';
      _ready = true;
    } catch (e) {
      debugPrint('analytics bootstrap skipped: $e');
    }
  }

  /// Один `app_open` на холодный старт процесса.
  static void trackAppOpen() {
    if (_appOpenSent) return;
    _appOpenSent = true;
    track('app_open');
  }

  /// Просмотр объявления — не чаще раза за сессию на один id.
  static void trackListingView({
    required String listingId,
    int? categoryId,
    String? source,
  }) {
    final id = listingId.trim();
    if (id.isEmpty || _viewedListings.contains(id)) return;
    _viewedListings.add(id);
    track('listing_view', {
      'listing_id': id,
      if (categoryId != null) 'category_id': categoryId,
      'source': source ?? 'unknown',
    });
  }

  /// Короткая причина ошибки. Текст ошибки не пишем: в нём могут быть
  /// данные пользователя.
  static String errorReason(Object error) {
    if (error is TimeoutException) return 'timeout';
    if (error is PostgrestException) return 'db_${error.code ?? 'unknown'}';
    if (error is StorageException) {
      return 'storage_${error.statusCode ?? 'unknown'}';
    }
    final type = '${error.runtimeType}';
    if (type.contains('Socket') ||
        type.contains('ClientException') ||
        type.contains('Handshake')) {
      return 'network';
    }
    return 'other';
  }

  static void track(String event, [Map<String, Object?>? props]) {
    if (kIsWeb) return;
    if (!allowedEvents.contains(event)) {
      debugPrint('analytics ignored unknown event: $event');
      return;
    }
    unawaited(_send(event, _sanitizeProps(props)));
  }

  static Map<String, Object?> _sanitizeProps(Map<String, Object?>? props) {
    if (props == null || props.isEmpty) return const {};
    final out = <String, Object?>{};
    for (final e in props.entries) {
      final key = e.key.trim();
      if (key.isEmpty || key.length > 40) continue;
      final v = e.value;
      if (v == null) continue;
      if (v is bool || v is num) {
        out[key] = v;
      } else {
        final s = '$v';
        if (s.isEmpty) continue;
        out[key] = s.length > 120 ? s.substring(0, 120) : s;
      }
      if (out.length >= 12) break;
    }
    return out;
  }

  static Future<void> _send(String event, Map<String, Object?> props) async {
    try {
      if (!_ready) await bootstrap();
      final deviceId = _deviceId;
      if (deviceId == null || deviceId.length < 8) return;

      final uid = currentUserUid.trim();
      await SupaFlow.client.from('analytics_events').insert({
        'event': event,
        'props': props,
        'device_id': deviceId,
        if (uid.isNotEmpty) 'user_id': uid,
        'platform': _platform,
        'app_version': _appVersion,
      }).timeout(const Duration(seconds: 8));
    } catch (e) {
      // Таблицы ещё нет / RLS / сеть — не мешаем пользователю.
      debugPrint('analytics skipped: $e');
    }
  }
}
