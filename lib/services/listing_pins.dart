import 'package:flutter/foundation.dart';

import '/backend/supabase/supabase.dart';

/// Сколько дней свежие из приложения держатся в 3-м слое
/// (supabase/listing_feed_layers.sql, app_config.app_fresh_days).
const int kAppFreshDays = 3;

/// id объявления → позиция в «Топе» (listing_pins).
/// Истёкшие закрепления сервер не отдаёт.
Future<Map<String, int>> fetchPinPositions() async {
  try {
    final rows = await SupaFlow.client
        .from('listing_pins')
        .select('listing_id, position')
        .timeout(const Duration(seconds: 8));
    return {
      for (final row in rows)
        row['listing_id'].toString(): (row['position'] as num?)?.toInt() ?? 0,
    };
  } catch (e) {
    debugPrint('pin positions skipped: $e');
    return const {};
  }
}

/// Слой ленты: 1 ручной Топ → 2 «Поделиться» → 3 свежие из приложения → 4 остальное.
int feedLayerFor({
  required String? origin,
  required DateTime? createdAt,
  int? pinPosition,
  int freshDays = kAppFreshDays,
  DateTime? now,
}) {
  if (pinPosition != null && pinPosition < 1000) return 1;
  if (pinPosition != null) return 2;
  if (origin != 'parse' && createdAt != null) {
    final age = (now ?? DateTime.now()).difference(createdAt);
    if (age < Duration(days: freshDays) && !age.isNegative) return 3;
  }
  return 4;
}

int feedLayerOf(
  ListingsRow row,
  Map<String, int> pins, {
  int freshDays = kAppFreshDays,
  DateTime? now,
}) =>
    feedLayerFor(
      origin: row.origin,
      createdAt: row.createdAt,
      pinPosition: row.id == null ? null : pins[row.id!],
      freshDays: freshDays,
      now: now,
    );

/// Для поиска: 4 слоя, внутри слоя — прежний порядок (или по позиции пина).
List<ListingsRow> feedSorted(
  List<ListingsRow> items,
  Map<String, int> pins, {
  int freshDays = kAppFreshDays,
}) {
  if (items.isEmpty) return items;
  final indexed = [for (var i = 0; i < items.length; i++) (i, items[i])];
  indexed.sort((a, b) {
    final layerA = feedLayerOf(a.$2, pins, freshDays: freshDays);
    final layerB = feedLayerOf(b.$2, pins, freshDays: freshDays);
    final byLayer = layerA.compareTo(layerB);
    if (byLayer != 0) return byLayer;
    if (layerA <= 2) {
      final posA = pins[a.$2.id] ?? 1 << 30;
      final posB = pins[b.$2.id] ?? 1 << 30;
      final byPos = posA.compareTo(posB);
      if (byPos != 0) return byPos;
    }
    return a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// Закреплённые — первыми по позиции, остальные в прежнем порядке.
List<T> pinnedFirst<T>(
  List<T> items,
  Map<String, int> positions,
  String? Function(T item) idOf,
) {
  if (positions.isEmpty) return items;
  final pinned = <T>[];
  final rest = <T>[];
  for (final item in items) {
    (positions.containsKey(idOf(item)) ? pinned : rest).add(item);
  }
  if (pinned.isEmpty) return items;
  pinned.sort((a, b) => positions[idOf(a)]!.compareTo(positions[idOf(b)]!));
  return [...pinned, ...rest];
}
