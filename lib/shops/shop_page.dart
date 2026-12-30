import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '/flutter_flow/flutter_flow_util.dart';
import '/services/analytics_service.dart';
import '/services/ekb_image_cache.dart';
import '/services/shops_service.dart';
import '/theme/ekb_typography.dart';
import 'shops_strip.dart';

/// Страница магазина (товары по категориям, корзина, заказ в WhatsApp
/// магазина) или услуги (запись через WhatsApp / звонок).
class ShopPage extends StatefulWidget {
  const ShopPage({super.key, required this.shop});

  final EkbShop shop;

  @override
  State<ShopPage> createState() => _ShopPageState();
}

class _ShopPageState extends State<ShopPage> {
  static const _bg = Color(0xFFF5F6FA);
  static const _blue = EkbTypography.brandBlue;
  static const _muted = Color(0xFF6D7180);

  late Future<List<EkbShopProduct>> _productsFuture;

  /// id товара → количество.
  final Map<String, int> _cart = {};
  final Map<String, GlobalKey> _sectionKeys = {};

  @override
  void initState() {
    super.initState();
    AnalyticsService.track('shop_view', {'shop_id': widget.shop.id});
    _productsFuture = widget.shop.isService
        ? Future.value(const <EkbShopProduct>[])
        : ShopsService.loadProducts(widget.shop.id);
  }

  String _t(String ru, String ky) =>
      FFLocalizations.of(context).getVariableText(ruText: ru, kyText: ky);

  String _money(int v) => '${groupPriceDigits(v)} ₽';

  int get _count => _cart.values.fold(0, (a, b) => a + b);

  List<ShopOrderLine> _lines(List<EkbShopProduct> products) => [
        for (final p in products)
          if ((_cart[p.id] ?? 0) > 0) ShopOrderLine(p, _cart[p.id]!),
      ];

  void _change(EkbShopProduct p, int delta) {
    HapticFeedback.selectionClick();
    setState(() {
      final q = (_cart[p.id] ?? 0) + delta;
      if (q <= 0) {
        _cart.remove(p.id);
      } else {
        _cart[p.id] = q.clamp(1, 99);
      }
    });
  }

  void _trackContact(String channel) => AnalyticsService.track('contact_tap', {
        'channel': channel,
        'shop_id': widget.shop.id,
        'source': 'shop',
      });

  /// Открыть WhatsApp магазина с готовым текстом. Не открылся — копируем
  /// текст и говорим об этом.
  Future<bool> _openWhatsApp(String text) async {
    final digits = whatsappDigits(
        widget.shop.whatsapp.isNotEmpty ? widget.shop.whatsapp : widget.shop.phone);
    var opened = false;
    if (digits.isNotEmpty) {
      _trackContact('whatsapp');
      try {
        opened = await launchUrl(
          Uri.parse('https://wa.me/$digits?text=${Uri.encodeComponent(text)}'),
          mode: LaunchMode.externalApplication,
        );
      } catch (e) {
        debugPrint('WhatsApp open failed: $e');
      }
    }
    if (opened) return true;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(_t('WhatsApp не открылся. Текст скопирован',
            'WhatsApp ачылган жок. Текст көчүрүлдү')),
      ));
    }
    return false;
  }

  Future<void> _call() async {
    final phone = widget.shop.phone.isNotEmpty
        ? widget.shop.phone
        : widget.shop.whatsapp;
    final digits = whatsappDigits(phone);
    if (digits.isEmpty) return;
    _trackContact('phone');
    try {
      await launchUrl(Uri(scheme: 'tel', path: '+$digits'));
    } catch (e) {
      debugPrint('Call failed: $e');
    }
  }

  // ---------- Услуга ----------

  Widget _serviceBody() {
    final shop = widget.shop;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _hero(),
        const SizedBox(height: 20),
        Text(
          _t('Запишитесь напрямую — администратор ответит в WhatsApp или по телефону.',
              'Түз жазылыңыз — администратор WhatsApp же телефон аркылуу жооп берет.'),
          style: EkbTypography.inter(fontSize: 15, color: _muted, height: 1.4),
        ),
        const SizedBox(height: 20),
        if (shop.whatsapp.isNotEmpty || shop.phone.isNotEmpty)
          _bigButton(
            label: _t('Записаться в WhatsApp', 'WhatsApp аркылуу жазылуу'),
            color: const Color(0xFF16A05A),
            icon: Icons.chat_rounded,
            onTap: () async {
              final ok = await _openWhatsApp(_t(
                  'Здравствуйте! Хочу записаться через EKBKG в «${shop.name}».',
                  'Саламатсызбы! EKBKG аркылуу жазылгым келет — «${shop.name}».'));
              if (ok) ShopsService.markUsed(shop.id);
            },
          ),
        if (shop.phone.isNotEmpty) ...[
          const SizedBox(height: 10),
          _bigButton(
            label: _t('Позвонить', 'Чалуу'),
            color: _blue,
            icon: Icons.call_rounded,
            onTap: () {
              ShopsService.markUsed(shop.id);
              _call();
            },
          ),
        ],
      ],
    );
  }

  // ---------- Магазин ----------

  Widget _hero() {
    final shop = widget.shop;
    final c = Color(shop.color);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c, Color.lerp(c, Colors.black, 0.35)!],
        ),
      ),
      child: Row(
        children: [
          shopLogo(shop, 52, radius: 16),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(shop.name,
                    style: EkbTypography.inter(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
                if (shop.kind.isNotEmpty)
                  Text(shop.kind,
                      style: EkbTypography.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.9))),
                if (shop.note.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(shop.note,
                        style: EkbTypography.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _shopBody(List<EkbShopProduct> products) {
    final cats = <String>[];
    for (final p in products) {
      final c = p.category.isEmpty ? _t('Товары', 'Товарлар') : p.category;
      if (!cats.contains(c)) cats.add(c);
    }
    String catOf(EkbShopProduct p) =>
        p.category.isEmpty ? _t('Товары', 'Товарлар') : p.category;
    for (final c in cats) {
      _sectionKeys.putIfAbsent(c, () => GlobalKey());
    }
    if (products.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _hero(),
          const SizedBox(height: 40),
          Center(
            child: Text(_t('Товары скоро появятся', 'Товарлар жакында кошулат'),
                style: EkbTypography.inter(fontSize: 15, color: _muted)),
          ),
        ],
      );
    }
    return Column(
      children: [
        if (cats.length > 1)
          SizedBox(
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              itemCount: cats.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ActionChip(
                label: Text(cats[i]),
                backgroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFFE6E8EE)),
                labelStyle: EkbTypography.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: EkbTypography.textPrimary),
                onPressed: () {
                  final ctx = _sectionKeys[cats[i]]?.currentContext;
                  if (ctx != null) {
                    Scrollable.ensureVisible(ctx,
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOutCubic);
                  }
                },
              ),
            ),
          ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                sliver: SliverToBoxAdapter(child: _hero()),
              ),
              for (final c in cats) ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
                  sliver: SliverToBoxAdapter(
                    child: Text(c,
                        key: _sectionKeys[c],
                        style: EkbTypography.inter(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: EkbTypography.textPrimary)),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 220,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.62,
                    ),
                    delegate: SliverChildListDelegate([
                      for (final p in products.where((p) => catOf(p) == c))
                        _productCard(p),
                    ]),
                  ),
                ),
              ],
              SliverToBoxAdapter(child: SizedBox(height: _count > 0 ? 110 : 32)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _productCard(EkbShopProduct p) {
    final q = _cart[p.id] ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Картинка берёт оставшуюся высоту — без переполнения на узких
        // экранах и с крупным шрифтом.
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFFEFF1F5),
              borderRadius: BorderRadius.circular(16),
            ),
            clipBehavior: Clip.antiAlias,
            child: p.img.isEmpty
                ? Center(
                    child: Icon(Icons.shopping_basket_outlined,
                        size: 36, color: Colors.black.withValues(alpha: 0.2)))
                : CachedNetworkImage(
                    imageUrl: p.img,
                    cacheManager: EkbImageCacheManager.instance,
                    fit: BoxFit.cover,
                    memCacheWidth: 480,
                    errorWidget: (_, __, ___) => const SizedBox.shrink(),
                  ),
          ),
        ),
        const SizedBox(height: 6),
        Text(p.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: EkbTypography.inter(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                height: 1.25,
                color: EkbTypography.textPrimary)),
        if (p.weight.isNotEmpty)
          Text(p.weight,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: EkbTypography.inter(fontSize: 12, color: _muted)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(_money(p.price),
                  style: EkbTypography.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: EkbTypography.textPrimary)),
            ),
            if (q == 0)
              _roundButton(Icons.add_rounded, () => _change(p, 1),
                  _t('В корзину', 'Себетке'))
            else
              _stepper(p, q),
          ],
        ),
      ],
    );
  }

  Widget _roundButton(IconData icon, VoidCallback onTap, String label) =>
      Semantics(
        button: true,
        label: label,
        child: Material(
          color: _blue,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
                width: 36,
                height: 36,
                child: Icon(icon, color: Colors.white, size: 22)),
          ),
        ),
      );

  Widget _stepper(EkbShopProduct p, int q) => Container(
        height: 36,
        decoration: BoxDecoration(
            color: _blue, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: () => _change(p, -1),
              child: const SizedBox(
                  width: 30,
                  height: 36,
                  child: Icon(Icons.remove_rounded,
                      color: Colors.white, size: 18)),
            ),
            Text('$q',
                style: EkbTypography.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white)),
            InkWell(
              onTap: () => _change(p, 1),
              child: const SizedBox(
                  width: 30,
                  height: 36,
                  child:
                      Icon(Icons.add_rounded, color: Colors.white, size: 18)),
            ),
          ],
        ),
      );

  Widget _bigButton({
    required String label,
    required Color color,
    required IconData icon,
    required VoidCallback onTap,
  }) =>
      SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
          ),
          onPressed: onTap,
          icon: Icon(icon),
          label: Text(label,
              style: EkbTypography.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white)),
        ),
      );

  /// Заказ ушёл — очистим корзину, когда лист закроется (без мелькания
  /// «Корзина пуста»).
  bool _clearCartAfterSheet = false;

  Future<void> _openCart(List<EkbShopProduct> products) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _CartSheet(
        shop: widget.shop,
        products: products,
        cart: _cart,
        onChanged: () => setState(() {}),
        sendOrder: _sendOrder,
      ),
    );
    if (_clearCartAfterSheet && mounted) {
      _clearCartAfterSheet = false;
      setState(_cart.clear);
    }
  }

  /// Возвращает true, если WhatsApp открылся.
  Future<bool> _sendOrder(String address, String phone, String comment,
      List<EkbShopProduct> products) async {
    final text = shopOrderText(
      shopName: widget.shop.name,
      lines: _lines(products),
      address: address,
      phone: phone,
      comment: comment,
      languageCode: FFLocalizations.of(context).languageCode,
    );
    final ok = await _openWhatsApp(text);
    if (ok) {
      ShopsService.markUsed(widget.shop.id);
      _clearCartAfterSheet = true;
    }
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final shop = widget.shop;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        foregroundColor: EkbTypography.textPrimary,
        title: Text(shop.name,
            style: EkbTypography.inter(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: EkbTypography.textPrimary)),
      ),
      body: shop.isService
          ? _serviceBody()
          : FutureBuilder<List<EkbShopProduct>>(
              future: _productsFuture,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                              FFLocalizations.of(context).getText('srcherr1'),
                              textAlign: TextAlign.center),
                          TextButton(
                            onPressed: () => setState(() {
                              _productsFuture =
                                  ShopsService.loadProducts(shop.id);
                            }),
                            child: Text(FFLocalizations.of(context)
                                .getText('srchret1')),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final products = snapshot.data!;
                return Stack(
                  children: [
                    Positioned.fill(child: _shopBody(products)),
                    if (_count > 0)
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 12 + MediaQuery.paddingOf(context).bottom,
                        child: Material(
                          color: _blue,
                          borderRadius: BorderRadius.circular(18),
                          elevation: 6,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => _openCart(products),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 14),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${_t('Корзина', 'Себет')} · $_count',
                                      style: EkbTypography.inter(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white),
                                    ),
                                  ),
                                  Text(
                                    _money(shopOrderTotal(_lines(products))),
                                    style: EkbTypography.inter(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
    );
  }
}

/// Корзина: позиции со счётчиками, адрес, телефон, комментарий и кнопка
/// «Отправить заказ в WhatsApp».
class _CartSheet extends StatefulWidget {
  const _CartSheet({
    required this.shop,
    required this.products,
    required this.cart,
    required this.onChanged,
    required this.sendOrder,
  });

  final EkbShop shop;
  final List<EkbShopProduct> products;
  final Map<String, int> cart;
  final VoidCallback onChanged;
  final Future<bool> Function(
          String address, String phone, String comment, List<EkbShopProduct>)
      sendOrder;

  @override
  State<_CartSheet> createState() => _CartSheetState();
}

class _CartSheetState extends State<_CartSheet> {
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _comment = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _address.dispose();
    _phone.dispose();
    _comment.dispose();
    super.dispose();
  }

  String _t(String ru, String ky) =>
      FFLocalizations.of(context).getVariableText(ruText: ru, kyText: ky);

  void _change(String id, int delta) {
    setState(() {
      final q = (widget.cart[id] ?? 0) + delta;
      if (q <= 0) {
        widget.cart.remove(id);
      } else {
        widget.cart[id] = q.clamp(1, 99);
      }
    });
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final lines = [
      for (final p in widget.products)
        if ((widget.cart[p.id] ?? 0) > 0) ShopOrderLine(p, widget.cart[p.id]!),
    ];
    final total = shopOrderTotal(lines);
    final canSend = lines.isNotEmpty &&
        _address.text.trim().isNotEmpty &&
        _phone.text.trim().isNotEmpty &&
        !_sending;
    InputDecoration deco(String label) => InputDecoration(
          labelText: label,
          filled: true,
          fillColor: const Color(0xFFF5F6FA),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        );
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        // Снизу — отступ от полоски Home на iPhone.
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 24 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${_t('Корзина', 'Себет')} · ${widget.shop.name}',
                style: EkbTypography.inter(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: EkbTypography.textPrimary)),
            const SizedBox(height: 8),
            if (lines.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(_t('Корзина пуста', 'Себет бош'),
                    textAlign: TextAlign.center),
              ),
            for (final l in lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.product.name,
                              style: EkbTypography.inter(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: EkbTypography.textPrimary)),
                          Text(
                              '${l.product.weight.isEmpty ? '' : '${l.product.weight} · '}'
                              '${groupPriceDigits(l.product.price)} ₽',
                              style: EkbTypography.inter(
                                  fontSize: 12,
                                  color: const Color(0xFF6D7180))),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => _change(l.product.id, -1),
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                    ),
                    Text('${l.qty}',
                        style: EkbTypography.inter(
                            fontSize: 15, fontWeight: FontWeight.w800)),
                    IconButton(
                      onPressed: () => _change(l.product.id, 1),
                      icon: const Icon(Icons.add_circle_outline_rounded),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _address,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.next,
              decoration: deco(_t('Адрес доставки', 'Жеткирүү дареги')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phone,
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: deco(_t('Телефон', 'Телефон')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _comment,
              maxLines: 2,
              decoration:
                  deco(_t('Комментарий (необязательно)', 'Комментарий (милдеттүү эмес)')),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(_t('Итого', 'Жалпы'),
                      style: EkbTypography.inter(
                          fontSize: 17, fontWeight: FontWeight.w800)),
                ),
                Text('${groupPriceDigits(total)} ₽',
                    style: EkbTypography.inter(
                        fontSize: 17, fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _t('Заказ уйдёт сообщением в WhatsApp магазина. Магазин подтвердит его и время доставки.',
                  'Заказ дүкөндүн WhatsApp\'ына билдирүү болуп жөнөтүлөт. Дүкөн заказды жана жеткирүү убактысын тастыктайт.'),
              style: EkbTypography.inter(
                  fontSize: 12, color: const Color(0xFF6D7180), height: 1.35),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 54,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A05A),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFC3C8D6),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: canSend
                    ? () async {
                        setState(() => _sending = true);
                        await widget.sendOrder(
                          _address.text,
                          _phone.text,
                          _comment.text,
                          widget.products,
                        );
                        if (!context.mounted) return;
                        setState(() => _sending = false);
                        // Не открылся WhatsApp — тоже закрываем, чтобы было
                        // видно сообщение «текст скопирован»; корзина цела.
                        Navigator.of(context).pop();
                      }
                    : null,
                icon: const Icon(Icons.chat_rounded),
                label: Text(
                    _t('Отправить заказ в WhatsApp', 'Заказды WhatsApp\'ка жөнөтүү'),
                    style: EkbTypography.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
