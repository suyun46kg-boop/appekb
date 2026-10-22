import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/components/ekb_listing_card.dart';

void main() {
  test('cuts the title repeated at the start', () {
    expect(stripTitleFromDescription('iPhone 13', 'iPhone 13, 128 ГБ, синий'),
        '128 ГБ, синий');
  });

  test('cuts the title with words in another order', () {
    expect(stripTitleFromDescription('Продаю диван угловой',
            'Угловой диван продаю. Почти новый'),
        'Почти новый');
  });

  test('ignores case, punctuation and ё', () {
    expect(stripTitleFromDescription('Ёлка искусственная!',
            'искусственная елка — 2 метра'),
        '2 метра');
  });

  test('keeps an opening bracket or quote after the title', () {
    expect(stripTitleFromDescription('iPhone 13', 'iPhone 13 (новый), 128 ГБ'),
        '(новый), 128 ГБ');
    expect(stripTitleFromDescription('Диван', 'Диван «Честер» — синий'),
        '«Честер» — синий');
    expect(stripTitleFromDescription('iPhone 13', 'iPhone 13 — 128 ГБ'),
        '128 ГБ');
  });

  test('hides a description that only repeats the title', () {
    expect(stripTitleFromDescription('iPhone 13', 'iPhone 13'), '');
    expect(stripTitleFromDescription('iPhone 13', '13 iphone!'), '');
  });

  test('keeps descriptions that do not start with the title', () {
    expect(stripTitleFromDescription('iPhone 13 Pro', 'iPhone 13, 128 ГБ'),
        'iPhone 13, 128 ГБ');
    expect(stripTitleFromDescription('iPhone 13', 'Новый iPhone 13'),
        'Новый iPhone 13');
    expect(stripTitleFromDescription('Диван', 'Диванный столик'),
        'Диванный столик');
  });
}
