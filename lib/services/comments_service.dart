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
    bool.fromEnvironment('EKB_COMMENTS', defaultValue: true);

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
    this.replyToId,
  });

  final String id;
  final String listingId;
  final String userId;
  final String userName;
  final String text;
  final DateTime? createdAt;

  /// Комментарий, на который это ответ.
  final String? replyToId;

  factory ListingComment.fromMap(Map<String, dynamic> m) => ListingComment(
        id: '${m['id'] ?? ''}',
        listingId: '${m['listing_id'] ?? ''}',
        userId: '${m['user_id'] ?? ''}',
        userName: '${m['user_name'] ?? ''}'.trim(),
        text: '${m['text'] ?? ''}'.trim(),
        createdAt: DateTime.tryParse('${m['created_at'] ?? ''}')?.toLocal(),
        replyToId: m['reply_to'] == null ? null : '${m['reply_to']}',
      );
}

/// Сервер отклонил комментарий: больше 5 в минуту или 30 в час.
class CommentRateLimitException implements Exception {
  const CommentRateLimitException();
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

// Те же правила — в базе (listing_comment_before_insert, listing_comments.sql).
final _linkPattern = RegExp(
  r'(https?://|www\.|\b[a-z0-9-]+\.(ru|com|kg|me|org|net|site|io|app|link|ly|su|рф)\b)',
  caseSensitive: false,
);
final _phoneLikePattern = RegExp(r'\+?\d[\d\s().-]{6,}\d');
final _handlePattern =
    RegExp(r'(^|[^a-z0-9_])@[a-z0-9_]{4,}', caseSensitive: false);
final _wordSplit = RegExp(r'[^a-zа-яёөүң0-9]+');

/// Числительные (ru и ky) и «плюс»: номер, записанный словами.
final _numberWord = RegExp(
  r'^(\d+|плюс|ноль|нуль|один|одна|два|две|три|четыре|пять|шесть|семь|восемь|'
  r'девять|десять|одиннадцать|двенадцать|тринадцать|четырнадцать|пятнадцать|'
  r'шестнадцать|семнадцать|восемнадцать|девятнадцать|двадцать|тридцать|сорок|'
  r'пятьдесят|шестьдесят|семьдесят|восемьдесят|девяносто|сто|двести|триста|'
  r'четыреста|пятьсот|шестьсот|семьсот|восемьсот|девятьсот|нөл|бир|эки|үч|'
  r'төрт|беш|алты|жети|сегиз|тогуз|он|жыйырма|отуз|кырк|элүү|алтымыш|'
  r'жетимиш|сексен|токсон|жүз)$',
);

/// Подряд столько числительных и групп цифр — это номер, а не цена.
const _numberRunLimit = 6;

/// Телефон (10+ цифр подряд с пробелами, скобками, дефисами или словами),
/// ссылка или @ник. В комментариях их не пропускаем: «пишите в WhatsApp …» —
/// частая схема обмана; связаться с продавцом можно кнопками на странице
/// объявления. Цены вроде «1 500 000» и «сто пятьдесят тысяч» проходят.
bool commentHasContacts(String text) {
  if (_linkPattern.hasMatch(text) || _handlePattern.hasMatch(text)) {
    return true;
  }
  if (_phoneLikePattern.allMatches(text).any(
      (m) => m[0]!.replaceAll(RegExp(r'\D'), '').length >= 10)) {
    return true;
  }
  var run = 0;
  for (final word in text.toLowerCase().split(_wordSplit)) {
    if (word.isEmpty) continue;
    run = _numberWord.hasMatch(word) ? run + 1 : 0;
    if (run >= _numberRunLimit) return true;
  }
  return false;
}

/// Сервер отклонил комментарий с телефоном или ссылкой.
class CommentContactsException implements Exception {
  const CommentContactsException();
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

  /// Имя автора, время и уведомления продавцу и тому, кому ответили,
  /// ставит сервер (supabase/listing_comments.sql).
  static Future<void> add(String listingId, String text,
      {String? replyTo}) async {
    if (currentUserUid.isEmpty) throw StateError('login_required');
    final body = normalizeComment(text);
    if (validateComment(body) != null) throw StateError('invalid');
    if (commentHasContacts(body)) throw const CommentContactsException();
    try {
      await SupaFlow.client.from('listing_comments').insert({
        'listing_id': listingId,
        'user_id': currentUserUid,
        'text': body,
        if (replyTo != null) 'reply_to': replyTo,
      }).timeout(const Duration(seconds: 10));
    } on PostgrestException catch (e) {
      if (e.message.contains('comment_rate_limit')) {
        throw const CommentRateLimitException();
      }
      if (e.message.contains('comment_contacts')) {
        throw const CommentContactsException();
      }
      rethrow;
    }
    revision.value++;
  }

  static Future<void> delete(String commentId) async {
    if (currentUserUid.isEmpty) throw StateError('login_required');
    final rows = await SupaFlow.client
        .from('listing_comments')
        .delete()
        .eq('id', commentId)
        .select('id')
        .timeout(const Duration(seconds: 10)) as List;
    if (rows.isEmpty) {
      throw StateError('comment $commentId was not deleted');
    }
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
