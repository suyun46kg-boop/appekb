import 'dart:ui' as ui show TextDirection;

import '/components/ekb_no_photo.dart';
import '/components/ekb_generated_cover.dart';
import '/components/ekb_play_badge.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/services/ekb_image_cache.dart';
import '/services/ekb_image_url.dart';
import '/services/category_interests.dart';
import '/services/favorites_service.dart';
import '/theme/ekb_typography.dart';
import '/components/shimmer_widgets.dart';
import '/backend/supabase/database/tables/listings.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

final _wordPattern = RegExp(r'[\p{L}\p{N}]+', unicode: true);

String _normalizeWord(String word) => word.toLowerCase().replaceAll('ё', 'е');

/// Sellers often start the description by repeating the title, sometimes
/// with the words in a different order ("iPhone 13" / "13 iPhone, 128 ГБ").
/// Returns the description without that repeat ("128 ГБ"), or '' if the
/// description is nothing but the title.
String stripTitleFromDescription(String title, String description) {
  final titleWords = _wordPattern
      .allMatches(title)
      .map((m) => _normalizeWord(m[0]!))
      .toList()
    ..sort();
  final descMatches = _wordPattern.allMatches(description).toList();
  if (titleWords.isEmpty || descMatches.length < titleWords.length) {
    return description.trim();
  }
  final leadingWords = descMatches
      .take(titleWords.length)
      .map((m) => _normalizeWord(m[0]!))
      .toList()
    ..sort();
  for (var i = 0; i < titleWords.length; i++) {
    if (titleWords[i] != leadingWords[i]) return description.trim();
  }
  if (descMatches.length == titleWords.length) return '';
  // Cut right after the title, then drop the separator that followed it
  // («, », « — », «. ») but keep an opening bracket or quote: «(новый)».
  final rest = description
      .substring(descMatches[titleWords.length - 1].end)
      .replaceFirst(_separatorPattern, '');
  if (rest.isEmpty) return '';
  return rest[0].toUpperCase() + rest.substring(1);
}

final _separatorPattern =
    RegExp(r'^[\s\p{Pd},.;:!?…/|)\]»”]+', unicode: true);

/// Product card matching the home screen (`dbdd`) design.
class EkbListingCard extends StatefulWidget {
  const EkbListingCard({
    super.key,
    required this.id,
    required this.title,
    required this.description,
    required this.priceText,
    this.imageUrl,
    this.publishedAt,
    this.categoryId,
    this.showDescription = true,
    this.hero = false,
    this.pinned = false,
    this.source,
  });

  factory EkbListingCard.fromListingsRow(ListingsRow row,
      {bool showDescription = true, bool pinned = false, String? source}) {
    return EkbListingCard(
      id: row.id ?? '0',
      title: row.title,
      description: row.description,
      // Отбрасываем копейки, а не округляем — как на остальных экранах.
      priceText: row.price?.truncateToDouble().toStringAsFixed(0),
      imageUrl: row.img,
      publishedAt: row.createdAt,
      categoryId: row.categoryId,
      showDescription: showDescription,
      pinned: pinned,
      source: source,
    );
  }

  /// [hero] — фото «вылетает» из карточки на страницу объявления.
  /// Включать только там, где одно объявление не может встретиться дважды
  /// на экране (иначе одинаковые Hero-теги ломают переход).
  factory EkbListingCard.fromJson(dynamic item,
      {bool hero = false, String? source}) {
    final rawDate = getJsonField(item, r'''$.created_at''')?.toString();
    return EkbListingCard(
      id: getJsonField(item, r'''$.id''')?.toString() ?? '0',
      title: getJsonField(item, r'''$.title''')?.toString(),
      description: getJsonField(item, r'''$.description''')?.toString(),
      priceText: getJsonField(item, r'''$.price''')?.toString(),
      imageUrl: getJsonField(item, r'''$.img''')?.toString(),
      publishedAt: rawDate == null || rawDate.isEmpty
          ? null
          : DateTime.tryParse(rawDate),
      categoryId: int.tryParse(
          getJsonField(item, r'''$.category_id''')?.toString() ?? ''),
      hero: hero,
      // Ленты запрашивают listing_pins(position): объект — значит в «Топе».
      pinned: item is Map && item['listing_pins'] is Map,
      source: source,
    );
  }

  static const double imageHeight = 125;
  static const double gridSpacing = 12;
  static const double maxTextScale = 1.3;

  /// Card height for the grid: photo + 2-line title + 2-line description +
  /// price. Content-based, so wider screens don't get taller, emptier cards.
  static double gridExtent(BuildContext context) {
    final scaler =
        MediaQuery.textScalerOf(context).clamp(maxScaleFactor: maxTextScale);
    double line(TextStyle s) => scaler.scale(s.fontSize!) * s.height!;
    return imageHeight +
        20 + // vertical padding
        line(EkbTypography.listingTitle) * 2 +
        line(EkbTypography.listingDesc) * 2 +
        line(EkbTypography.price) +
        8 + // gaps between title, description and price
        1; // rounding slack
  }

  static const cardShadows = [
    BoxShadow(
      color: Color(0x16000000),
      blurRadius: 12,
      offset: Offset(0, 4),
      spreadRadius: -1,
    ),
    BoxShadow(
      color: Color(0x08000000),
      blurRadius: 3,
      offset: Offset(0, 1),
    ),
  ];

  final String id;
  final String? title;
  final String? description;
  final String? priceText;
  final String? imageUrl;
  final DateTime? publishedAt;
  final int? categoryId;
  final bool showDescription;
  final bool hero;

  /// Закреплено в «Топе» (listing_pins) — значок на фото.
  final bool pinned;

  /// Где показана карточка (лента, поиск…) — только для аналитики.
  final String? source;

  @override
  State<EkbListingCard> createState() => _EkbListingCardState();
}

class _EkbListingCardState extends State<EkbListingCard> {
  bool _isFavorite = false;

  @override
  void initState() {
    super.initState();
    FavoritesService.revision.addListener(_loadFavoriteState);
    _loadFavoriteState();
  }

  @override
  void dispose() {
    FavoritesService.revision.removeListener(_loadFavoriteState);
    super.dispose();
  }

  Future<void> _loadFavoriteState() async {
    final id = widget.id;
    // Набор уже в памяти — без async на каждую карточку при каждом лайке.
    final isFavorite = FavoritesService.isFavoriteNow(id) ??
        await FavoritesService.isFavorite(id);
    // Карточку могли переиспользовать под другое объявление, пока ждали.
    if (mounted && id == widget.id && isFavorite != _isFavorite) {
      setState(() => _isFavorite = isFavorite);
    }
  }

  Future<void> _toggleFavorite() async {
    HapticFeedback.lightImpact();
    setState(() => _isFavorite = !_isFavorite);
    final nowFavorite = await FavoritesService.toggle(widget.id);
    if (nowFavorite) {
      CategoryInterests.recordStrong(widget.categoryId);
    }
    if (mounted && nowFavorite != _isFavorite) {
      setState(() => _isFavorite = nowFavorite);
    }
  }

  bool _photoFailed = false;

  /// No photo (or it failed to load) → [EkbGeneratedCover] shows the title.
  bool get _hasPhoto => !_photoFailed && (widget.imageUrl?.isNotEmpty ?? false);

  // errorWidget runs during build, so switch to the cover on the next frame.
  void _onPhotoError() {
    if (_photoFailed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _photoFailed = true);
    });
  }

  @override
  void didUpdateWidget(EkbListingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) _photoFailed = false;
    // Без ключей в сетке состояние карточки может достаться другому
    // объявлению (например, после «потянуть для обновления») — перечитываем
    // «Избранное» для нового id.
    if (oldWidget.id != widget.id) {
      _isFavorite = false;
      _loadFavoriteState();
    }
  }

  String _title(BuildContext context) => valueOrDefault<String>(
        widget.title?.trim(),
        FFLocalizations.of(context).getText('srchttl1'),
      );

  @override
  Widget build(BuildContext context) {
    // The card has a fixed height; beyond 1.3x the title and price can't fit.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: EkbListingCard.maxTextScale,
      child: _buildCard(context),
    );
  }

  /// Тот же тег, что у фото на странице объявления (pagpage_widget.dart).
  Widget _withHero(Widget child) => widget.hero
      ? Hero(
          tag: 'listing-image-${widget.id}',
          child: Material(type: MaterialType.transparency, child: child),
        )
      : child;

  Widget _buildCard(BuildContext context) {
    return InkWell(
      onTap: () {
        context.pushNamed(
          PagpageWidget.routeName,
          queryParameters: {
            'idproductpage': serializeParam(widget.id, ParamType.String),
            'src': widget.source,
            // Страница сразу показывает фото, заголовок и цену из карточки,
            // пока грузится остальное (и фото «перелетает» из ленты).
            if (_hasPhoto)
              'previewImg': serializeParam(
                  ekbStorageThumbUrl(widget.imageUrl), ParamType.String),
            'previewTitle': serializeParam(widget.title, ParamType.String),
            if (!isNegotiatedPriceText(widget.priceText))
              'previewPrice': serializeParam(
                formatListingPriceLabelFromText(context, widget.priceText),
                ParamType.String,
              ),
          }.withoutNulls,
        );
      },
      borderRadius: BorderRadius.circular(5),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(5),
          boxShadow: EkbListingCard.cardShadows,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: EkbListingCard.imageHeight,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _withHero(
                    _hasPhoto
                        ? EkbVideoCover(
                            imageUrl: widget.imageUrl,
                            child: _ListingImage(
                              imageUrl: widget.imageUrl!,
                              categoryId: widget.categoryId,
                              onError: _onPhotoError,
                            ),
                          )
                        : EkbGeneratedCover(
                            title: _title(context),
                            description: widget.description,
                            categoryId: widget.categoryId,
                          ),
                  ),
                  if (widget.pinned)
                    const Positioned(top: 8, left: 8, child: _TopBadge()),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: _FavoriteButton(
                      isFavorite: _isFavorite,
                      onTap: _toggleFavorite,
                      onLight: !_hasPhoto,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: LayoutBuilder(builder: _buildText),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The grid fixes the card height, so the description gets only the lines
  /// left after the title and price (2, 1 or none) instead of overflowing.
  /// Without a photo the title is already on the cover, so it isn't repeated
  /// and the description gets up to 4 lines.
  /// Регэксп и замеры TextPainter дорогие, а карточки в сетке
  /// перестраиваются часто: считаем заново, только когда что-то поменялось.
  Object? _textLayoutKey;
  late ({String description, int descLines, bool showDate}) _textLayout;

  Widget _buildText(BuildContext context, BoxConstraints constraints) {
    const gap = 4.0;
    final title = _title(context);
    final showTitle = _hasPhoto;
    // «Договорная» в карточке не показываем — только реальную цену.
    final showPrice = !isNegotiatedPriceText(widget.priceText);
    final price = showPrice
        ? formatListingPriceLabelFromText(context, widget.priceText)
        : '';
    final date = formatListingShortDate(context, widget.publishedAt);

    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    final key = (
      title,
      widget.description,
      widget.showDescription,
      showTitle,
      price,
      date,
      constraints,
      textScaler,
      textDirection,
    );
    if (key != _textLayoutKey) {
      _textLayoutKey = key;
      _textLayout = _measureText(
        constraints: constraints,
        title: title,
        showTitle: showTitle,
        showPrice: showPrice,
        price: price,
        date: date,
        textScaler: textScaler,
        textDirection: textDirection,
      );
    }
    final (:description, :descLines, :showDate) = _textLayout;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle)
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: EkbTypography.listingTitle,
          ),
        if (descLines > 0) ...[
          if (showTitle) const SizedBox(height: gap),
          Text(
            description,
            maxLines: descLines,
            overflow: TextOverflow.ellipsis,
            style: EkbTypography.listingDesc,
          ),
        ],
        const Spacer(),
        Row(
          // Без цены дата остаётся справа, как у остальных карточек.
          mainAxisAlignment: showPrice
              ? MainAxisAlignment.spaceBetween
              : MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            if (showPrice)
              Flexible(
                child: Text(
                  price,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EkbTypography.price,
                ),
              ),
            if (showDate) ...[
              if (showPrice) const SizedBox(width: _dateGap),
              Text(date, maxLines: 1, style: EkbTypography.meta),
            ],
          ],
        ),
      ],
    );
  }

  static const _dateGap = 8.0;

  ({String description, int descLines, bool showDate}) _measureText({
    required BoxConstraints constraints,
    required String title,
    required bool showTitle,
    required bool showPrice,
    required String price,
    required String date,
    required TextScaler textScaler,
    required ui.TextDirection textDirection,
  }) {
    const gap = 4.0;
    const dateGap = _dateGap;
    final description =
        stripTitleFromDescription(title, widget.description ?? '');

    Size measure(String text, TextStyle style,
        {int maxLines = 1, double maxWidth = double.infinity}) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        maxLines: maxLines,
        ellipsis: '…',
        textDirection: textDirection,
        textScaler: textScaler,
      )..layout(maxWidth: maxWidth);
      final size = painter.size;
      painter.dispose();
      return size;
    }

    final width = constraints.maxWidth;
    final titleHeight = showTitle
        ? measure(title, EkbTypography.listingTitle,
                    maxLines: 2, maxWidth: width)
                .height +
            gap
        : 0.0;
    final priceSize =
        showPrice ? measure(price, EkbTypography.price) : Size.zero;
    final dateSize =
        date.isEmpty ? Size.zero : measure(date, EkbTypography.meta);
    final showDate = date.isNotEmpty &&
        (!showPrice || priceSize.width + dateGap + dateSize.width <= width);
    final footerHeight = showPrice ? priceSize.height : dateSize.height;

    var descLines = 0;
    if (widget.showDescription && description.isNotEmpty) {
      final lineHeight = measure('А', EkbTypography.listingDesc).height;
      final free = constraints.maxHeight - titleHeight - footerHeight - gap;
      descLines = (free / lineHeight).floor().clamp(0, showTitle ? 2 : 4);
    }

    return (
      description: description,
      descLines: descLines,
      showDate: showDate,
    );
  }
}

/// Loading placeholder with the exact size and layout of [EkbListingCard],
/// so the grid doesn't jump when real cards arrive.
class EkbListingCardSkeleton extends StatelessWidget {
  const EkbListingCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: EkbListingCard.gridExtent(context),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(5),
        boxShadow: EkbListingCard.cardShadows,
      ),
      clipBehavior: Clip.antiAlias,
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerBox(
            width: double.infinity,
            height: EkbListingCard.imageHeight,
            borderRadius: BorderRadius.zero,
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, 14, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerBox(width: double.infinity, height: 12),
                  SizedBox(height: 8),
                  ShimmerBox(width: 100, height: 12),
                  SizedBox(height: 12),
                  ShimmerBox(width: double.infinity, height: 10),
                  SizedBox(height: 10),
                  ShimmerBox(width: 110, height: 10),
                  Spacer(),
                  ShimmerBox(width: 80, height: 14),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopBadge extends StatelessWidget {
  const _TopBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFFFC21A),
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1)),
        ],
      ),
      child: Text(
        'Топ',
        style: EkbTypography.inter(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: EkbTypography.textPrimary,
        ),
      ),
    );
  }
}

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({
    required this.isFavorite,
    required this.onTap,
    this.onLight = false,
  });

  final bool isFavorite;
  final VoidCallback onTap;

  /// On the light no-photo cover a white outline would be invisible.
  final bool onLight;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        child: Icon(
          isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          size: 21,
          color: isFavorite
              ? const Color(0xFFFF4D67).withValues(alpha: onLight ? 0.8 : 0.55)
              : onLight
                  ? const Color(0xFF111827).withValues(alpha: 0.28)
                  : Colors.white.withValues(alpha: 0.55),
        ),
      ),
    );
  }
}

class _ListingImage extends StatelessWidget {
  const _ListingImage({
    required this.imageUrl,
    required this.onError,
    this.categoryId,
  });

  final String imageUrl;
  final int? categoryId;

  /// Called when the photo can't be loaded, so the card can show its cover.
  final VoidCallback onError;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final cardWidth = (screenWidth > 900
            ? screenWidth / 4
            : (screenWidth > 600 ? screenWidth / 3 : screenWidth / 2))
        .clamp(160.0, 320.0);
    final memCacheWidth = (cardWidth * dpr).round();
    // Small server-side copy for the grid; the detail page keeps the original.
    final thumbUrl = ekbStorageThumbUrl(imageUrl);

    Widget image(String url, Widget Function() onFail) => CachedNetworkImage(
          imageUrl: url,
          cacheManager: EkbImageCacheManager.instance,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          memCacheWidth: memCacheWidth,
          fadeInDuration: const Duration(milliseconds: 250),
          placeholder: (_, __) => const ShimmerBox(
            width: double.infinity,
            height: double.infinity,
            borderRadius: BorderRadius.zero,
          ),
          errorWidget: (_, __, ___) => onFail(),
        );

    Widget cover() {
      onError();
      // Shown for the one frame before the card swaps in its cover.
      return EkbNoPhoto(categoryId: categoryId);
    }

    // Thumb → original → cover.
    if (thumbUrl.isEmpty || thumbUrl == imageUrl) {
      return image(imageUrl, cover);
    }
    return image(thumbUrl, () => image(imageUrl, cover));
  }
}
