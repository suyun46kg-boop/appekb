import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '/backend/supabase/supabase.dart';

/// Магазины и услуги на главной (лента вместо баннеров).
///
/// Выключено, пока в базе нет таблиц `shops` и `shop_products`
/// (supabase/shops.sql). Порядок включения:
///   1. применить SQL и добавить магазины/товары в базу;
///   2. поменять defaultValue ниже на true и выпустить обновление
///      (или собрать с --dart-define=EKB_SHOPS=true для проверки).
/// Если магазинов в базе нет или они не загрузились, на главной остаются
/// баннеры, как раньше.
const bool kShopsEnabled =
    bool.fromEnvironment('EKB_SHOPS', defaultValue: false);

/// Магазин (доставка) или услуга (запись).
class EkbShop {
  const EkbShop({
    required this.id,
    required this.name,
    this.kind = '',
    this.isService = false,
    this.color = 0xFF2F55E4,
    this.logoUrl = '',
    this.whatsapp = '',
    this.phone = '',
    this.note = '',
    this.sortOrder = 0,
  });

  final String id;
  final String name;

  /// «Продукты из Кыргызстана», «Салон красоты»…
  final String kind;
  final bool isService;
  final int color;
  final String logoUrl;
  final String whatsapp;
  final String phone;

  /// «Доставка завтра», «Запись каждый день»…
  final String note;
  final int sortOrder;

  static int parseColor(String? hex) {
    final h = (hex ?? '').replaceAll('#', '').trim();
    if (h.length != 6) return 0xFF2F55E4;
    final v = int.tryParse(h, radix: 16);
    return v == null ? 0xFF2F55E4 : 0xFF000000 | v;
  }

  factory EkbShop.fromMap(Map<String, dynamic> m) => EkbShop(
        id: '${m['id'] ?? ''}',
        name: '${m['name'] ?? ''}'.trim(),
        kind: '${m['kind'] ?? ''}'.trim(),
        isService: '${m['type'] ?? ''}' == 'service',
        color: parseColor(m['color']?.toString()),
        logoUrl: '${m['logo_url'] ?? ''}'.trim(),
        whatsapp: '${m['whatsapp'] ?? ''}'.trim(),
        phone: '${m['phone'] ?? ''}'.trim(),
        note: '${m['note'] ?? ''}'.trim(),
        sortOrder: (m['sort_order'] as num?)?.toInt() ?? 0,
      );

  String get initials {
    final parts =
        name.split(RegExp(r'[\s\-]+')).where((p) => p.isNotEmpty).toList();
    return parts.take(2).map((p) => p[0]).join().toUpperCase();
  }
}

class EkbShopProduct {
  const EkbShopProduct({
    required this.id,
    required this.name,
    required this.price,
    this.category = '',
    this.weight = '',
    this.img = '',
  });

  final String id;
  final String name;

  /// Целые рубли.
  final int price;
  final String category;

  /// «500 г», «1 л»…
  final String weight;
  final String img;

  factory EkbShopProduct.fromMap(Map<String, dynamic> m) => EkbShopProduct(
        id: '${m['id'] ?? ''}',
        name: '${m['name'] ?? ''}'.trim(),
        price: (m['price'] as num?)?.truncate() ?? 0,
        category: '${m['category'] ?? ''}'.trim(),
        weight: '${m['weight'] ?? ''}'.trim(),
        img: '${m['img'] ?? ''}'.trim(),
      );
}

/// Сначала то, чем человек уже пользовался (недавнее — выше), потом —
/// по порядку, заданному в базе.
List<EkbShop> sortShopsForUser(List<EkbShop> shops, List<String> recentIds) {
  final rank = <String, int>{
    for (var i = 0; i < recentIds.length; i++) recentIds[i]: i,
  };
  final list = [...shops];
  list.sort((a, b) {
    final ra = rank[a.id], rb = rank[b.id];
    if (ra != null && rb != null) return ra.compareTo(rb);
    if (ra != null) return -1;
    if (rb != null) return 1;
    return a.sortOrder.compareTo(b.sortOrder);
  });
  return list;
}

/// Номер для wa.me: только цифры, российский 8XXXXXXXXXX → 7XXXXXXXXXX,
/// 10 цифр → +7. Иначе — как есть (например, +996…).
String whatsappDigits(String phone) {
  var d = phone.replaceAll(RegExp(r'\D'), '');
  if (d.length == 11 && d.startsWith('8')) d = '7${d.substring(1)}';
  if (d.length == 10) d = '7$d';
  return d;
}

/// Позиция корзины для текста заказа.
class ShopOrderLine {
  const ShopOrderLine(this.product, this.qty);
  final EkbShopProduct product;
  final int qty;
}

int shopOrderTotal(List<ShopOrderLine> lines) =>
    lines.fold(0, (sum, l) => sum + l.product.price * l.qty);

/// Текст заказа, который уходит в WhatsApp магазина.
String shopOrderText({
  required String shopName,
  required List<ShopOrderLine> lines,
  required String address,
  required String phone,
  String comment = '',
  required String languageCode,
}) {
  final ru = languageCode.startsWith('ru');
  String money(int v) =>
      '${v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} ₽';
  final b = StringBuffer()
    ..writeln(ru
        ? 'Здравствуйте! Заказ через EKBKG — «$shopName»:'
        : 'Саламатсызбы! EKBKG аркылуу заказ — «$shopName»:');
  for (final l in lines) {
    final w = l.product.weight.isEmpty ? '' : ' (${l.product.weight})';
    b.writeln('• ${l.product.name}$w × ${l.qty} — ${money(l.product.price * l.qty)}');
  }
  b.writeln(ru
      ? 'Итого: ${money(shopOrderTotal(lines))}'
      : 'Жалпы: ${money(shopOrderTotal(lines))}');
  if (address.trim().isNotEmpty) {
    b.writeln('${ru ? 'Адрес' : 'Дарек'}: ${address.trim()}');
  }
  if (phone.trim().isNotEmpty) {
    b.writeln('${ru ? 'Телефон' : 'Телефон'}: ${phone.trim()}');
  }
  if (comment.trim().isNotEmpty) {
    b.writeln('${ru ? 'Комментарий' : 'Комментарий'}: ${comment.trim()}');
  }
  return b.toString().trimRight();
}

class ShopsService {
  static List<EkbShop>? _shops;
  static final Map<String, List<EkbShopProduct>> _products = {};
  static const _recentKey = 'shops_recent_v1';

  /// Активные магазины и услуги. Ошибка сети — то, что уже загружали,
  /// или пусто (тогда на главной остаются баннеры).
  static Future<List<EkbShop>> loadShops() async {
    try {
      final rows = await SupaFlow.client
          .from('shops')
          .select()
          .eq('is_active', true)
          // По умолчанию в postgrest order() — по убыванию.
          .order('sort_order', ascending: true)
          .order('created_at', ascending: true)
          .timeout(const Duration(seconds: 8)) as List;
      _shops = rows
          .whereType<Map<String, dynamic>>()
          .map(EkbShop.fromMap)
          .where((s) => s.id.isNotEmpty && s.name.isNotEmpty)
          .toList();
    } catch (_) {
      return _shops ?? const <EkbShop>[];
    }
    return _shops!;
  }

  /// Ленту для главной: магазины + порядок «где уже был — первыми».
  static Future<List<EkbShop>> loadShopsForHome() async {
    final shops = await loadShops();
    if (shops.isEmpty) return shops;
    return sortShopsForUser(shops, await recentShopIds());
  }

  static Future<List<EkbShopProduct>> loadProducts(String shopId) async {
    try {
      final rows = await SupaFlow.client
          .from('shop_products')
          .select()
          .eq('shop_id', shopId)
          .eq('is_active', true)
          // По умолчанию в postgrest order() — по убыванию.
          .order('sort_order', ascending: true)
          .order('created_at', ascending: true)
          .timeout(const Duration(seconds: 8)) as List;
      _products[shopId] = rows
          .whereType<Map<String, dynamic>>()
          .map(EkbShopProduct.fromMap)
          .where((p) => p.id.isNotEmpty && p.name.isNotEmpty)
          .toList();
    } catch (_) {
      final cached = _products[shopId];
      if (cached != null) return cached;
      rethrow;
    }
    return _products[shopId]!;
  }

  static Future<List<String>> recentShopIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(_recentKey) ?? const <String>[];
    } catch (_) {
      return const <String>[];
    }
  }

  /// Человек заказал или записался — этот магазин будет первым в ленте.
  static Future<void> markUsed(String shopId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ids = [...(prefs.getStringList(_recentKey) ?? const <String>[])]
        ..remove(shopId)
        ..insert(0, shopId);
      await prefs.setStringList(_recentKey, ids.take(20).toList());
    } catch (_) {}
  }
}
