import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '/auth/supabase_auth/auth_util.dart';
import '/backend/supabase/supabase.dart';

class ModerationService {
  ModerationService._();

  static Set<String>? _blockedUserIdsCache;

  /// Меняется, когда меняется список заблокированных (загрузили, кого-то
  /// заблокировали, вышли из аккаунта) — ленты убирают их объявления сразу.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Заблокированные текущим аккаунтом, без запроса в сеть (то, что уже
  /// загружено). Для гостя и чужого кэша — пусто.
  static Set<String> get blockedIdsNow {
    final uid = currentUserUid;
    if (uid.isEmpty || _cacheOwner != uid) return const <String>{};
    return _blockedUserIdsCache ?? const <String>{};
  }

  /// Объявление из ленты (JSON с полем user_id) от заблокированного продавца.
  static bool isFromBlockedSeller(dynamic item) {
    if (item is! Map) return false;
    final userId = item['user_id']?.toString() ?? '';
    return userId.isNotEmpty && blockedIdsNow.contains(userId);
  }

  /// Ленты: убираем объявления заблокированных продавцов.
  static List<dynamic> withoutBlocked(List<dynamic> items) {
    if (blockedIdsNow.isEmpty) return items;
    return items.where((item) => !isFromBlockedSeller(item)).toList();
  }

  /// Чей это кэш (uid). Нужен, чтобы после входа/смены аккаунта не
  /// показывать пустой «гостевой» список блокировок.
  static String? _cacheOwner;

  static Future<Set<String>> getBlockedUserIds({bool forceRefresh = false}) async {
    final uid = currentUserUid;
    if (!forceRefresh &&
        _blockedUserIdsCache != null &&
        _cacheOwner == uid) {
      return _blockedUserIdsCache!;
    }

    // Гостю блокировки не нужны; пустой список не кэшируем.
    if (uid.isEmpty) {
      return <String>{};
    }

    try {
      final rows = await SupaFlow.client
          .from('user_blocks')
          .select('blocked_user_id')
          .eq('blocker_id', uid) as List;
      final loaded = rows
          .map((e) => e['blocked_user_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet();
      final changed = _cacheOwner != uid ||
          !setEquals(_blockedUserIdsCache ?? const <String>{}, loaded);
      _blockedUserIdsCache = loaded;
      _cacheOwner = uid;
      if (changed) revision.value++;
    } catch (_) {
      // Ошибка сети: отдаём то, что уже знали для этого аккаунта,
      // но не запоминаем пустой список — в следующий раз попробуем снова.
      return (_cacheOwner == uid ? _blockedUserIdsCache : null) ??
          <String>{};
    }
    return _blockedUserIdsCache!;
  }

  static Future<bool> isUserBlocked(String? userId) async {
    if (userId == null || userId.isEmpty) {
      return false;
    }
    final blocked = await getBlockedUserIds();
    return blocked.contains(userId);
  }

  static const _anonReporterKey = 'anon_reporter_id';

  /// Один id жалобщика на устройство гостя: повторная жалоба на то же
  /// объявление упирается в уникальный индекс, а не создаёт «нового»
  /// жалобщика (раньше один гость мог набрать порог автоскрытия).
  @visibleForTesting
  static Future<String> anonReporterId() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_anonReporterKey);
    if (saved != null && saved.startsWith('anon_')) return saved;
    final id = 'anon_${DateTime.now().microsecondsSinceEpoch}'
        '_${Random.secure().nextInt(1 << 32)}';
    await prefs.setString(_anonReporterKey, id);
    return id;
  }

  static Future<void> reportListing({
    required String listingId,
    required String reason,
    String? details,
  }) async {
    final row = <String, dynamic>{
      'listing_id': listingId,
      'reason': reason,
      if (details != null && details.trim().isNotEmpty)
        'details': details.trim(),
    };

    if (currentUserUid.isEmpty) {
      // У гостя нет права UPDATE, поэтому upsert (INSERT … ON CONFLICT DO
      // UPDATE) всегда падал, и жалобы гостей не доходили до базы.
      // Обычная вставка проходит по политике listing_reports_insert_anon.
      try {
        await SupaFlow.client
            .from('listing_reports')
            .insert({...row, 'reporter_id': await anonReporterId()});
      } on PostgrestException catch (e) {
        if (e.code == '23505') return; // уже жаловался — это успех
        debugPrint('guest report failed: ${e.code} ${e.message}');
      } catch (e) {
        debugPrint('guest report failed: $e');
      }
      // Для гостя без окна ошибки, как и раньше.
      return;
    }

    await SupaFlow.client.from('listing_reports').upsert(
      {...row, 'reporter_id': currentUserUid},
      onConflict: 'listing_id,reporter_id',
    );
  }

  static Future<void> blockUser(String blockedUserId) async {
    if (currentUserUid.isEmpty) {
      throw StateError('login_required');
    }
    if (blockedUserId.isEmpty || blockedUserId == currentUserUid) {
      throw StateError('invalid_user');
    }
    await SupaFlow.client.from('user_blocks').upsert(
      {
        'blocker_id': currentUserUid,
        'blocked_user_id': blockedUserId,
      },
      onConflict: 'blocker_id,blocked_user_id',
    );
    _blockedUserIdsCache = {
      if (_cacheOwner == currentUserUid) ...?_blockedUserIdsCache,
      blockedUserId,
    };
    _cacheOwner = currentUserUid;
    revision.value++;
  }

  static void clearCache() {
    _blockedUserIdsCache = null;
    _cacheOwner = null;
    revision.value++;
  }
}
