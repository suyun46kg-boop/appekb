import 'package:flutter/foundation.dart';

import '/backend/supabase/supabase.dart';

/// Цифры «О нас» из таблицы `app_stats` (одна строка id = 1).
///
/// Таблицу применяет владелец сам (`supabase/app_stats.sql`). Пока её нет
/// или запрос не удался — [fetchAppStats] возвращает null, и блок с
/// цифрами на экране «О нас» просто не показывается. Существующие экраны
/// эту таблицу не трогают.
class AppStats {
  const AppStats({
    required this.usersText,
    required this.listingsText,
    required this.newWeekText,
    required this.viewsWeekText,
  });

  /// «Сколько нас» / «Ваше объявление увидят … человек».
  final String usersText;
  final String listingsText;
  final String newWeekText;
  final String viewsWeekText;

  factory AppStats.fromMap(Map<String, dynamic> m) {
    String t(String key) => '${m[key] ?? ''}'.trim();
    return AppStats(
      usersText: t('users_text'),
      listingsText: t('listings_text'),
      newWeekText: t('new_week_text'),
      viewsWeekText: t('views_week_text'),
    );
  }

  /// Пустые строки не показываем как «есть цифры».
  bool get hasAnyValue =>
      usersText.isNotEmpty ||
      listingsText.isNotEmpty ||
      newWeekText.isNotEmpty ||
      viewsWeekText.isNotEmpty;
}

/// Грузит строку id = 1. При любой ошибке (нет таблицы, сеть, RLS) — null.
Future<AppStats?> fetchAppStats() async {
  try {
    final row = await SupaFlow.client
        .from('app_stats')
        .select(
          'users_text, listings_text, new_week_text, views_week_text',
        )
        .eq('id', 1)
        .maybeSingle()
        .timeout(const Duration(seconds: 8));
    if (row == null) return null;
    final stats = AppStats.fromMap(Map<String, dynamic>.from(row));
    return stats.hasAnyValue ? stats : null;
  } catch (e) {
    debugPrint('app_stats load skipped: $e');
    return null;
  }
}
