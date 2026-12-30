import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

import '/backend/supabase/supabase.dart';

/// «Отправьте 5 друзьям — поставим на первое место».
///
/// Считает сервер (supabase/listing_boost.sql). Отправка засчитывается,
/// когда друг открывает ссылку автора или когда автор отправил её в
/// мессенджер и пробыл там [kMinShareAway]. На N-й отправке объявление
/// поднимается и попадает в «Топ» на несколько дней.
/// Включается в админке (app_config.boost_enabled) без выпуска обновления.
class BoostProgress {
  const BoostProgress({
    required this.shares,
    required this.needed,
    this.boostedAt,
    this.nextBoostAt,
  });

  final int shares;
  final int needed;
  final DateTime? boostedAt;

  /// Раньше этого времени повторное поднятие не сработает.
  final DateTime? nextBoostAt;

  bool get isComplete => shares >= needed;

  /// null — функция выключена в админке или ответ непонятный.
  static BoostProgress? fromMap(Map<String, dynamic> m) {
    if (m['enabled'] != true) return null;
    final needed = (m['needed'] as num?)?.toInt() ?? 0;
    if (needed < 1) return null;
    final shares = ((m['shares'] as num?)?.toInt() ?? 0).clamp(0, needed);
    DateTime? date(String key) =>
        DateTime.tryParse('${m[key] ?? ''}')?.toLocal();
    return BoostProgress(
      shares: shares,
      needed: needed,
      boostedAt: date('boosted_at'),
      nextBoostAt: date('next_boost_at'),
    );
  }
}

/// Меньше — «открыл мессенджер и сразу вышел», не засчитываем.
const Duration kMinShareAway = Duration(seconds: 5);

/// Части имён пакетов (Android) и типов действий (iOS) мессенджеров.
/// «Копировать», «Заметки», «Файлы» и т. п. сюда не входят.
const List<String> _messengerMarkers = [
  'telegram', 'ph.telegra.', 'whatsapp', 'instagram', 'vkontakte', 'com.vk.',
  'viber', 'facebook.orca', 'facebook.katana', 'ok.android', 'com.imo.',
  'oneme', 'messaging', 'activity.message', 'mms', 'snapchat', 'discord',
  'signal', 'tiktok', 'musically',
];

bool isMessengerShareTarget(String raw) {
  final r = raw.toLowerCase();
  return _messengerMarkers.any(r.contains);
}

/// Можно ли засчитать выбор в окне «Поделиться». Часть Android-прошивок
/// не сообщает, что выбрано (пустой raw), — тогда решает только время.
bool shareTargetCounts(ShareResultStatus status, String raw) {
  if (status == ShareResultStatus.dismissed) return false;
  if (raw.trim().isEmpty) return true;
  return isMessengerShareTarget(raw);
}

/// Отправка автора: сервер засчитает не чаще раза в 10 секунд.
Future<void> recordShareTap(String listingId, String app) async {
  try {
    final result = await SupaFlow.client.rpc(
      'record_listing_share_tap',
      params: {'p_listing_id': listingId, 'p_app': app.trim()},
    ).timeout(const Duration(seconds: 8));
    debugPrint('boost share: server $result');
  } catch (e) {
    debugPrint('share tap skipped: $e');
  }
}

/// При любой ошибке (нет функции, сеть) — null, блок не показывается.
Future<BoostProgress?> fetchBoostProgress(String listingId) async {
  try {
    final res = await SupaFlow.client.rpc(
      'get_listing_boost_progress',
      params: {'p_listing_id': listingId},
    ).timeout(const Duration(seconds: 8));
    if (res is! Map) return null;
    return BoostProgress.fromMap(Map<String, dynamic>.from(res));
  } catch (e) {
    debugPrint('boost progress skipped: $e');
    return null;
  }
}
