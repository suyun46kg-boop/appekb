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
  });

  test('length counted like Postgres char_length (code points)', () {
    expect(validateComment('😀' * kCommentMaxLength), isNull);
    expect(validateComment('😀' * (kCommentMaxLength + 1)), 'too_long');
  });
}
