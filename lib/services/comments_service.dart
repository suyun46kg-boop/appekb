import 'package:flutter/foundation.dart';

import '/auth/supabase_auth/auth_util.dart';
import '/backend/supabase/supabase.dart';
import '/services/moderation_service.dart';

/// Комментарии к объявлениям.
///
/// Выключено, пока в базе нет таблиц `listing_comments` и
/// `listing_comment_reports` (supabase/listing_comments.sql). Включение:
///   1. применить SQL;
///   2. поменять defaultValue ниже на true и выпустить обновление
///      (или собрать с --dart-define=EKB_COMMENTS=true для проверки).
const bool kCommentsEnabled =
    bool.fromEnvironment('EKB_COMMENTS', defaultValue: false);

/// Максимальная длина комментария (то же ограничение — в базе).
const int kCommentMaxLength = 500;

class ListingComment {
  const ListingComment({
    required this.id,
    required this.listingId,
    required this.userId,
    required this.userName,
    required this.text,
    this.createdAt,
  });

  final String id;
  final String listingId;
  final String userId;
  final String userName;
  final String text;
  final DateTime? createdAt;

  factory ListingComment.fromMap(Map<String, dynamic> m) => ListingComment(
        id: '${m['id'] ?? ''}',
        listingId: '${m['listing_id'] ?? ''}',
        userId: '${m['user_id'] ?? ''}',
        userName: '${m['user_name'] ?? ''}'.trim(),
        text: '${m['text'] ?? ''}'.trim(),
        createdAt: DateTime.tryParse('${m['created_at'] ?? ''}')?.toLocal(),
      );
}

/// Текст комментария перед отправкой: без лишних пробелов и пустых строк
/// подряд.
String normalizeComment(String text) => text
    .replaceAll('\r\n', '\n')
    .replaceAll(RegExp(r'[ \t]+'), ' ')
    .replaceAll(RegExp(r'\n{3,}'), '\n\n')
    .trim();

/// null — можно отправлять; иначе 'empty' или 'too_long'.
String? validateComment(String text) {
  final t = normalizeComment(text);
  if (t.isEmpty) return 'empty';
  // Считаем как Postgres char_length (по символам Unicode), иначе эмодзи
  // «весили» бы вдвое и кнопка «Отправить» гасла раньше времени.
  if (t.runes.length > kCommentMaxLength) return 'too_long';
  return null;
}

abstract final class CommentsService {
  /// Меняется после добавления / удаления — страница объявления обновляет
  /// блок комментариев.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Последние комментарии (новые сверху), без заблокированных авторов.
  static Future<List<ListingComment>> load(String listingId,
      {int limit = 50}) async {
    final rows = await SupaFlow.client
        .from('listing_comments')
        .select()
        .eq('listing_id', listingId)
        .order('created_at', ascending: false)
        .limit(limit)
        .timeout(const Duration(seconds: 8)) as List;
    final blocked = ModerationService.blockedIdsNow;
    return rows
        .whereType<Map<String, dynamic>>()
        .map(ListingComment.fromMap)
        .where((c) =>
            c.id.isNotEmpty && c.text.isNotEmpty && !blocked.contains(c.userId))
        .toList();
  }

  static Future<void> add(String listingId, String text) async {
    if (currentUserUid.isEmpty) throw StateError('login_required');
    final body = normalizeComment(text);
    if (validateComment(body) != null) throw StateError('invalid');
    String userName = '';
    try {
      final rows = await UserTable()
          .querySingleRow(queryFn: (q) => q.eqOrNull('id', currentUserUid))
          .timeout(const Duration(seconds: 8));
      if (rows.isNotEmpty) userName = rows.first.name?.trim() ?? '';
    } catch (_) {
      // Имя необязательно — покажем «Пользователь».
    }
    await SupaFlow.client.from('listing_comments').insert({
      'listing_id': listingId,
      'user_id': currentUserUid,
      'user_name': userName,
      'text': body,
    }).timeout(const Duration(seconds: 10));
    revision.value++;
  }

  static Future<void> delete(String commentId) async {
    await SupaFlow.client
        .from('listing_comments')
        .delete()
        .eq('id', commentId)
        .timeout(const Duration(seconds: 10));
    revision.value++;
  }

  /// Жалоба на комментарий. Повторная жалоба того же человека — успех.
  static Future<void> report(String commentId, String reason) async {
    if (currentUserUid.isEmpty) throw StateError('login_required');
    try {
      await SupaFlow.client.from('listing_comment_reports').insert({
        'comment_id': commentId,
        'reporter_id': currentUserUid,
        'reason': reason,
      }).timeout(const Duration(seconds: 10));
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;
    }
  }
}
