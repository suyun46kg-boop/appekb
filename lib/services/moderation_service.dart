import '/auth/supabase_auth/auth_util.dart';
import '/backend/supabase/supabase.dart';

class ModerationService {
  ModerationService._();

  static Set<String>? _blockedUserIdsCache;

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
      _blockedUserIdsCache = rows
          .map((e) => e['blocked_user_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet();
      _cacheOwner = uid;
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

  static Future<void> reportListing({
    required String listingId,
    required String reason,
    String? details,
  }) async {
    final reporterId = currentUserUid.isNotEmpty
        ? currentUserUid
        : 'anon_${DateTime.now().millisecondsSinceEpoch}';

    try {
      await SupaFlow.client.from('listing_reports').upsert(
        {
          'listing_id': listingId,
          'reporter_id': reporterId,
          'reason': reason,
          if (details != null && details.trim().isNotEmpty)
            'details': details.trim(),
        },
        onConflict: 'listing_id,reporter_id',
      );
    } catch (e) {
      // If guest report fails due to database RLS policies (e.g. authenticated-only in older schema),
      // do not throw an unhandled exception that blocks the guest experience or App Store review.
      if (currentUserUid.isEmpty) {
        return;
      }
      rethrow;
    }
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
  }

  static void clearCache() {
    _blockedUserIdsCache = null;
    _cacheOwner = null;
  }
}
