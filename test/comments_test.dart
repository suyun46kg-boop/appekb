import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/services/comments_service.dart';

void main() {
  test('normalize: spaces and empty lines collapsed, trimmed', () {
    expect(normalizeComment('  Салам   досум \r\n\r\n\r\n\r\nканчадан?  '),
        'Салам досум \n\nканчадан?');
  });

  test('validation', () {
    expect(validateComment('   \n  '), 'empty');
    expect(validateComment('Канча турат?'), isNull);
    expect(validateComment('a' * kCommentMaxLength), isNull);
    expect(validateComment('a' * (kCommentMaxLength + 1)), 'too_long');
  });

  test('comment from database row', () {
    final c = ListingComment.fromMap({
      'id': '1',
      'listing_id': 'L',
      'user_id': 'U',
      'user_name': ' Бека ',
      'text': ' Салам ',
      'created_at': '2026-12-06T10:00:00Z',
    });
    expect(c.userName, 'Бека');
    expect(c.text, 'Салам');
    expect(c.createdAt, isNotNull);
    expect(c.replyToId, isNull);
  });

  test('phones and links are rejected, prices and sizes pass', () {
    for (final t in [
      'звоните +7 912 345-67-89',
      'ватсап 89123456789',
      '+996 (555) 12 34 56',
      'смотри https://example.com',
      'пиши t.me/ekbkg',
      'сайт www.avito.ru',
      'mysite.kg',
      'пиши в телегу @ekbkg_shop',
      'восемь девятьсот двенадцать триста сорок пять шестьдесят семь',
      'восемь 912 три четыре пять 67',
      'сегиз тогуз жүз он эки үч төрт',
    ]) {
      expect(commentHasContacts(t), isTrue, reason: t);
    }
    for (final t in [
      'Ещё продаётся? Отдадите за 1 500 000?',
      'Объём 1.5, пробег 120 000 км',
      'Размер 42-44, т.е. M',
      'Салам, кайсы районго?',
      'Отдадите за сто пятьдесят тысяч?',
      'Бир бала керек, эки кыз да болот',
      'Цена 2 500, размер 42 44',
      'e-mail не нужен, @ это собака',
    ]) {
      expect(commentHasContacts(t), isFalse, reason: t);
    }
  });

  test('reply keeps the id of the answered comment', () {
    final c = ListingComment.fromMap(
        {'id': '2', 'user_id': 'U', 'text': 'Да', 'reply_to': '1'});
    expect(c.replyToId, '1');
  });

  test('length counted like Postgres char_length (code points)', () {
    expect(validateComment('😀' * kCommentMaxLength), isNull);
    expect(validateComment('😀' * (kCommentMaxLength + 1)), 'too_long');
  });
}
