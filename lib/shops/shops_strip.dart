import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '/flutter_flow/flutter_flow_util.dart';
import '/services/ekb_image_cache.dart';
import '/services/shops_service.dart';
import '/theme/ekb_typography.dart';
import 'shop_page.dart';

/// Лента «Магазины и услуги» на главной — на месте баннеров.
/// Плитки той же формы, что категории, но своего цвета; логотип и название;
/// без автоскролла, один лёгкий сдвиг-подсказка, что лента листается.
class ShopsStrip extends StatefulWidget {
  const ShopsStrip({
    super.key,
    required this.shops,
    required this.recentIds,
    this.horizontalPadding = 20,
  });

  final List<EkbShop> shops;
  final List<String> recentIds;
  final double horizontalPadding;

  @override
  State<ShopsStrip> createState() => _ShopsStripState();
}

class _ShopsStripState extends State<ShopsStrip> {
  static const _tileBg = Color(0xFFE9EFFF);
  static const _tileText = Color(0xFF1F3AA8);
  static const _tileHeight = 92.0;
  static const _gap = 8.0;

  /// Подсказку показываем один раз за запуск приложения.
  static bool _nudged = false;

  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    if (!_nudged && widget.shops.length > 4) {
      _nudged = true;
      Future.delayed(const Duration(milliseconds: 700), _nudge);
    }
  }

  Future<void> _nudge() async {
    if (!mounted || !_scroll.hasClients) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    await _scroll.animateTo(64,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic);
    if (!mounted || !_scroll.hasClients) return;
    await Future<void>.delayed(const Duration(milliseconds: 250));
    // Человек уже сам листает ленту — не выдёргиваем её обратно.
    if (!mounted || !_scroll.hasClients || (_scroll.offset - 64).abs() > 1) {
      return;
    }
    await _scroll.animateTo(0,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOutCubic);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _open(EkbShop shop) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ShopPage(shop: shop)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = FFLocalizations.of(context);
    final pad = widget.horizontalPadding;
    return LayoutBuilder(builder: (context, constraints) {
      // Ширина плитки — как у категорий: 4 в ряд.
      final tileWidth =
          ((constraints.maxWidth - pad * 2 - _gap * 3) / 4).clamp(72.0, 140.0);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 4, pad, 10),
            child: Text(
              l10n.getVariableText(
                ruText: 'Магазины и услуги',
                kyText: 'Дүкөндөр жана кызматтар',
              ),
              style: EkbTypography.inter(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: EkbTypography.textPrimary,
              ),
            ),
          ),
          SizedBox(
            height: _tileHeight,
            child: ListView.separated(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: pad),
              itemCount: widget.shops.length,
              separatorBuilder: (_, __) => const SizedBox(width: _gap),
              itemBuilder: (context, i) => SizedBox(
                width: tileWidth,
                child: _tile(widget.shops[i]),
              ),
            ),
          ),
        ],
      );
    });
  }

  Widget _tile(EkbShop shop) {
    final radius = BorderRadius.circular(12);
    final usedBefore = widget.recentIds.contains(shop.id);
    return Semantics(
      button: true,
      label: shop.name,
      excludeSemantics: true,
      onTap: () => _open(shop),
      child: Material(
        color: _tileBg,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(shop),
          child: Stack(
            children: [
              Positioned(
                left: 9,
                top: 10,
                // Не наезжать на точку «уже был».
                right: usedBefore ? 18 : 10,
                child: Text(
                  shop.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: EkbTypography.category.copyWith(color: _tileText),
                ),
              ),
              Positioned(
                right: 7,
                bottom: 7,
                child: _logo(shop, 40),
              ),
              if (usedBefore)
                Positioned(
                  top: 7,
                  right: 7,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF7A2F),
                      shape: BoxShape.circle,
                      border: Border.all(color: _tileBg, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Логотип магазина: картинка из базы или буквы названия в цвете магазина.
Widget shopLogo(EkbShop shop, double size, {double radius = 12}) {
  Widget initials() => Center(
        child: Text(
          shop.initials,
          style: EkbTypography.inter(
            fontSize: size * 0.38,
            fontWeight: FontWeight.w800,
            color: Color(shop.color),
          ),
        ),
      );
  return Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: const [
        BoxShadow(color: Color(0x1F1F3AA8), blurRadius: 8, offset: Offset(0, 2)),
      ],
    ),
    clipBehavior: Clip.antiAlias,
    child: shop.logoUrl.isEmpty
        ? initials()
        : CachedNetworkImage(
            imageUrl: shop.logoUrl,
            cacheManager: EkbImageCacheManager.instance,
            fit: BoxFit.cover,
            memCacheWidth: (size * 3).round(),
            errorWidget: (_, __, ___) => initials(),
          ),
  );
}

Widget _logo(EkbShop shop, double size) => shopLogo(shop, size);
