import 'package:shared_preferences/shared_preferences.dart';

/// Сколько раз человек поделился своим объявлением (для «Отправьте 5
/// друзьям»). Приложение видит только открытие окна «Поделиться», а не
/// дошло ли сообщение до друга, поэтому одно нажатие засчитывается не
/// чаще раза в [kShareCountCooldown]. Защита от накрутки — на сервере
/// (этап с наградой; пока выключен, см. kBoostCounterLive).
const int kSharesForBoost = 5;
const Duration kShareCountCooldown = Duration(seconds: 5);

/// Засчитать ли новую отправку: окно не отменено и прошло достаточно
/// времени с прошлой засчитанной.
bool shouldCountShare({
  required bool dismissed,
  required DateTime? lastCounted,
  required DateTime now,
}) {
  if (dismissed) return false;
  if (lastCounted == null) return true;
  return now.difference(lastCounted) >= kShareCountCooldown;
}

abstract final class BoostShares {
  static String _countKey(String id) => 'boost_shares_$id';
  static String _timeKey(String id) => 'boost_shares_at_$id';

  static Future<int> count(String listingId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_countKey(listingId)) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Возвращает новое значение счётчика (не больше [kSharesForBoost]).
  static Future<int> record(String listingId, {required bool dismissed}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final current = prefs.getInt(_countKey(listingId)) ?? 0;
      final lastMs = prefs.getInt(_timeKey(listingId));
      final now = DateTime.now();
      final last =
          lastMs == null ? null : DateTime.fromMillisecondsSinceEpoch(lastMs);
      if (current >= kSharesForBoost ||
          !shouldCountShare(dismissed: dismissed, lastCounted: last, now: now)) {
        return current;
      }
      final next = current + 1;
      await prefs.setInt(_countKey(listingId), next);
      await prefs.setInt(_timeKey(listingId), now.millisecondsSinceEpoch);
      return next;
    } catch (_) {
      return count(listingId);
    }
  }
}
