import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '/auth/supabase_auth/auth_util.dart';
import '/backend/category_utils.dart';
import '/backend/supabase/supabase.dart';
import 'category_interests.dart';
import 'category_subscriptions.dart';
import 'comments_service.dart';
import 'moderation_service.dart';

enum FeedKind {
  /// Новое объявление в выбранной категории.
  listing,

  /// Комментарий к моему объявлению.
  comment,

  /// Ответ на мой комментарий.
  reply,
}

class FeedItem {
  const FeedItem({
    required this.kind,
    required this.id,
    required this.listingId,
    required this.title,
    required this.createdAt,
    this.imageUrl,
    this.price,
    this.city,
    this.categoryId,
    this.userName = '',
    this.text = '',
  });

  final FeedKind kind;
  final String id;
  final String listingId;
  final String title;
  final DateTime createdAt;
  final String? imageUrl;
  final num? price;
  final String? city;
  final int? categoryId;

  /// Автор и текст комментария.
  final String userName;
  final String text;

  static FeedItem? fromListing(Map<String, dynamic> m) {
    final id = '${m['id'] ?? ''}';
    final created = DateTime.tryParse('${m['created_at'] ?? ''}');
    if (id.isEmpty || created == null) return null;
    return FeedItem(
      kind: FeedKind.listing,
      id: id,
      listingId: id,
      title: '${m['title'] ?? ''}'.trim(),
      createdAt: created,
      imageUrl: m['img'] as String?,
      price: m['price'] as num?,
      city: m['city'] as String?,
      categoryId: (m['category_id'] as num?)?.toInt(),
    );
  }

  /// [m] — строка listing_comments с вложенным объявлением `listings`.
  static FeedItem? fromComment(Map<String, dynamic> m, FeedKind kind) {
    final comment = ListingComment.fromMap(m);
    final listing = m['listings'];
    final created = comment.createdAt;
    if (comment.id.isEmpty || created == null || listing is! Map) return null;
    return FeedItem(
      kind: kind,
      id: comment.id,
      listingId: comment.listingId,
      title: '${listing['title'] ?? ''}'.trim(),
      createdAt: created,
      imageUrl: listing['img'] as String?,
      categoryId: (listing['category_id'] as num?)?.toInt(),
      userName: comment.userName,
      text: comment.text,
    );
  }
}

/// [complete] false — часть данных не загрузилась: показать можно, но
/// отмечать всё просмотренным нельзя.
typedef FeedResult = ({List<FeedItem> items, bool complete});

/// Лента уведомлений. Отдельной таблицы нет: собирается из объявлений и
/// комментариев за [_period]. «Просмотрено до» хранится на телефоне.
abstract final class NotificationsFeed {
  static const _seenKey = 'notifications_seen_at';
  static const _period = Duration(days: 7);
  static const _throttle = Duration(minutes: 2);
  static const _timeout = Duration(seconds: 10);

  /// null — ещё не загружали (или сменился аккаунт).
  static final ValueNotifier<List<FeedItem>?> items = ValueNotifier(null);

  /// Есть непросмотренное — красная точка на колокольчике.
  static final ValueNotifier<bool> hasNew = ValueNotifier(false);

  @visibleForTesting
  static Future<FeedResult> Function() loader = _load;

  static Future<bool>? _running;
  static DateTime? _loadedAt;
  static String? _owner;
  static bool _complete = false;

  /// Обновить ленту. Без [force] — не чаще раза в [_throttle].
  /// Возвращает false, если загрузить не удалось.
  static Future<bool> refresh({bool force = false}) async {
    final running = _running;
    if (running != null) {
      final ok = await running;
      // Выбор категорий мог измениться уже после начала той загрузки.
      return force ? await refresh(force: true) : ok;
    }
    final loadedAt = _loadedAt;
    if (!force &&
        _owner == currentUserUid &&
        loadedAt != null &&
        DateTime.now().difference(loadedAt) < _throttle) {
      return true;
    }
    final run = _refresh();
    _running = run;
    try {
      return await run;
    } finally {
      if (identical(_running, run)) _running = null;
    }
  }

  static Future<bool> _refresh() async {
    final uid = currentUserUid;
    if (_owner != uid) {
      _owner = uid;
      _loadedAt = null;
      items.value = null;
      hasNew.value = false;
    }
    try {
      final result = await loader();
      // Пока грузили, вышли или вошли в другой аккаунт.
      if (currentUserUid != uid) return false;
      final sorted = [...result.items]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _complete = result.complete;
      if (result.complete) _loadedAt = DateTime.now();

      var seen = await seenAt();
      if (seen == null && result.complete) {
        // Первый запуск: старые объявления новостью не считаем.
        seen = sorted.isEmpty ? DateTime.now() : sorted.first.createdAt;
        await _saveSeen(seen);
      }
      items.value = sorted;
      hasNew.value = seen != null &&
          sorted.isNotEmpty &&
          sorted.first.createdAt.isAfter(seen);
      return true;
    } catch (e) {
      debugPrint('notifications feed failed: $e');
      return false;
    }
  }

  static Future<DateTime?> seenAt() async {
    final prefs = await SharedPreferences.getInstance();
    return DateTime.tryParse(prefs.getString(_seenKey) ?? '');
  }

  /// Ленту открыли — точка гаснет. Берём время самой новой записи, а не
  /// часы телефона: они могут спешить.
  static Future<void> markSeen() async {
    final list = items.value;
    if (list == null || !_complete) return;
    hasNew.value = false;
    if (list.isEmpty) return;
    final newest = list.first.createdAt;
    final seen = await seenAt();
    if (seen == null || newest.isAfter(seen)) await _saveSeen(newest);
  }

  static Future<void> _saveSeen(DateTime at) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_seenKey, at.toUtc().toIso8601String());
  }

  @visibleForTesting
  static void reset() {
    items.value = null;
    hasNew.value = false;
    loader = _load;
    _running = null;
    _loadedAt = null;
    _owner = null;
    _complete = false;
  }

  static Future<FeedResult> _load() async {
    final since = DateTime.now().toUtc().subtract(_period).toIso8601String();
    final uid = currentUserUid;
    final blocked = await ModerationService.getBlockedUserIds();

    final listings = await _listings(since, uid, blocked);
    var comments = const <FeedItem>[];
    var complete = true;
    if (kCommentsEnabled && uid.isNotEmpty) {
      try {
        comments = await _comments(since, uid, blocked);
      } catch (e) {
        complete = false;
        debugPrint('notifications feed comments failed: $e');
      }
    }
    return (items: [...listings, ...comments], complete: complete);
  }

  /// Те же категории, по которым приходят пуши.
  static Future<List<FeedItem>> _listings(
    String since,
    String uid,
    Set<String> blocked,
  ) async {
    final roots = {
      ...await CategorySubscriptions.load(),
      ...await CategoryInterests.activeIds(),
    };
    if (roots.isEmpty) return const [];
    await CategoryParents.ensureLoadedAsync();
    final ids = {
      ...roots,
      for (final id in CategoryParents.parents.value.keys)
        if (roots.contains(CategoryParents.rootOf(id))) id,
    };
    final rows = await SupaFlow.client
        .from('listings')
        .select('id,title,price,city,img,category_id,user_id,created_at')
        .inFilter('category_id', ids.toList())
        .gte('created_at', since)
        .order('created_at', ascending: false)
        .limit(50)
        .timeout(_timeout) as List;
    return [
      for (final row in rows.whereType<Map<String, dynamic>>())
        if (!_isMineOrBlocked(row, uid, blocked))
          if (FeedItem.fromListing(row) case final item?) item,
    ];
  }

  static Future<List<FeedItem>> _comments(
    String since,
    String uid,
    Set<String> blocked,
  ) async {
    const listing = 'id,title,img,category_id,user_id';
    final client = SupaFlow.client;

    Future<List> toMyListings() async => await client
        .from('listing_comments')
        .select('*,listings!inner($listing)')
        .eq('listings.user_id', uid)
        .neq('user_id', uid)
        .gte('created_at', since)
        .order('created_at', ascending: false)
        .limit(30)
        .timeout(_timeout) as List;

    Future<List> toMyComments() async {
      final mine = await client
          .from('listing_comments')
          .select('id')
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(100)
          .timeout(_timeout) as List;
      if (mine.isEmpty) return const [];
      return await client
          .from('listing_comments')
          .select('*,listings($listing)')
          .inFilter('reply_to', [for (final row in mine) row['id'] as String])
          .neq('user_id', uid)
          .gte('created_at', since)
          .order('created_at', ascending: false)
          .limit(30)
          .timeout(_timeout) as List;
    }

    final results = await Future.wait([toMyListings(), toMyComments()]);
    // Ответ мне под моим же объявлением есть в обоих списках — одна строка.
    final byId = <String, FeedItem>{};
    for (final (index, rows) in results.indexed) {
      final kind = index == 0 ? FeedKind.comment : FeedKind.reply;
      for (final row in rows.whereType<Map<String, dynamic>>()) {
        if (_isMineOrBlocked(row, uid, blocked)) continue;
        final item = FeedItem.fromComment(row, kind);
        if (item != null) byId[item.id] = item;
      }
    }
    return byId.values.toList();
  }

  static bool _isMineOrBlocked(
    Map<String, dynamic> row,
    String uid,
    Set<String> blocked,
  ) {
    final author = '${row['user_id'] ?? ''}';
    return author.isNotEmpty && (author == uid || blocked.contains(author));
  }
}
