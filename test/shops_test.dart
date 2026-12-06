import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/services/shops_service.dart';

EkbShop _s(String id, int order) => EkbShop(id: id, name: id, sortOrder: order);

void main() {
  test('shops used before come first, most recent first', () {
    final shops = [_s('a', 1), _s('b', 2), _s('c', 3), _s('d', 4)];
    final sorted = sortShopsForUser(shops, ['c', 'a']);
    expect(sorted.map((s) => s.id), ['c', 'a', 'b', 'd']);
  });

  test('new user: order from the database', () {
    final shops = [_s('b', 2), _s('a', 1)];
    expect(sortShopsForUser(shops, const []).map((s) => s.id), ['a', 'b']);
  });

  test('whatsapp number normalization', () {
    expect(whatsappDigits('8 (900) 123-45-67'), '79001234567');
    expect(whatsappDigits('+7 900 123 45 67'), '79001234567');
    expect(whatsappDigits('9001234567'), '79001234567');
    expect(whatsappDigits('+996 555 123 456'), '996555123456');
    expect(whatsappDigits(''), '');
  });

  test('order text: lines, total, address; kopecks never appear', () {
    const kurut = EkbShopProduct(id: '1', name: 'Курут', price: 290, weight: '200 г');
    const kazy = EkbShopProduct(id: '2', name: 'Казы', price: 1450);
    final lines = [const ShopOrderLine(kurut, 2), const ShopOrderLine(kazy, 1)];
    expect(shopOrderTotal(lines), 2030);
    final text = shopOrderText(
      shopName: 'Азия',
      lines: lines,
      address: 'Малышева 51',
      phone: '+7 900',
      languageCode: 'ru',
    );
    expect(text, contains('Курут (200 г) × 2 — 580 ₽'));
    expect(text, contains('Итого: 2 030 ₽'));
    expect(text, contains('Адрес: Малышева 51'));
    expect(text, isNot(contains('Комментарий')));
    expect(shopOrderText(shopName: 'Азия', lines: lines, address: '',
        phone: '', languageCode: 'ky'), startsWith('Саламатсызбы'));
  });

  test('shop from database row', () {
    final s = EkbShop.fromMap({
      'id': 'x', 'name': ' Bella Vista ', 'type': 'service', 'color': '#B23A78',
    });
    expect(s.name, 'Bella Vista');
    expect(s.isService, isTrue);
    expect(s.color, 0xFFB23A78);
    expect(s.initials, 'BV');
    expect(EkbShop.parseColor('bad'), 0xFF2F55E4);
  });
}
