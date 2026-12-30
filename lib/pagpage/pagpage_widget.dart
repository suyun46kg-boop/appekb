import 'dart:async';

import '/components/ekb_no_photo.dart';
import '/backend/phone_utils.dart';
import '/backend/supabase/supabase.dart';
import '/auth/supabase_auth/auth_util.dart';
import '/flutter_flow/flutter_flow_util.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import '/components/ekb_listing_card.dart';
import '/services/ekb_image_cache.dart';
import '/services/ekb_image_url.dart';
import '/services/share_links.dart';
import '/services/analytics_service.dart';
import '/services/category_interests.dart';
import '/services/favorites_service.dart';
import '/services/listing_photos.dart';
import '/services/listing_video.dart';
import '/components/ekb_play_badge.dart';
import '/comments/comments_section.dart';
import '/services/comments_service.dart';
import '/services/moderation_service.dart';
import '/theme/ekb_breakpoints.dart';
import 'pagpage_model.dart';
export 'pagpage_model.dart';

/// Слайд галереи объявления: фото или видео (оно идёт первым).
class _ListingMedia {
  const _ListingMedia.photo(this.url)
      : isVideo = false,
        posterUrl = '';
  const _ListingMedia.video(this.url, {this.posterUrl = ''}) : isVideo = true;

  final String url;
  final bool isVideo;

  /// Кадр из видео, пока ролик загружается. Пусто — кадра нет.
  final String posterUrl;
}

List<_ListingMedia> _listingMediaItems(ListingsRow listing) {
  return [
    for (final item in listingMediaSequence(
      photos: listingPhotoUrls(listing.img, listing.images),
      video: listing.video,
    ))
      item.isVideo
          ? _ListingMedia.video(
              item.url,
              posterUrl:
                  isListingVideoPoster(listing.img) ? listing.img!.trim() : '',
            )
          : _ListingMedia.photo(item.url),
  ];
}

class PagpageWidget extends StatefulWidget {
  const PagpageWidget({
    super.key,
    String? idproductpage,
    this.previewImg,
    this.previewTitle,
    this.previewPrice,
    this.source,
  }) : idproductpage = idproductpage ?? '1';

  final String idproductpage;

  /// Уменьшенное фото из карточки ленты: показываем его сразу, пока грузится
  /// объявление, — тогда фото плавно «прилетает» из карточки (Hero).
  final String? previewImg;

  /// Заголовок и цена из карточки — видны сразу, пока грузится остальное.
  final String? previewTitle;
  final String? previewPrice;

  /// Откуда открыли (лента, поиск, пуш…) — только для аналитики.
  final String? source;

  static String routeName = 'pagpage';
  static String routePath = '/pagpage';

  @override
  State<PagpageWidget> createState() => _PagpageWidgetState();
}

class _PagpageWidgetState extends State<PagpageWidget> {
  late PagpageModel _model;
  late Future<ListingsRow?> _listingFuture;

  /// Дольше не ждём: показываем «Не удалось загрузить» и «Повторить».
  static const _loadTimeout = Duration(seconds: 8);
  late Future<List<ListingsRow>> _recommendationsFuture;

  final scaffoldKey = GlobalKey<ScaffoldState>();
  final _scrollController = ScrollController();

  static const _bg = Color(0xFFF1F4FB);
  static const _blue = Color(0xFF1A56DB);
  static const _green = Color(0xFF16A34A);
  static const _text = Color(0xFF0F172A);
  static const _text2 = Color(0xFF475569);
  static const _text3 = Color(0xFF94A3B8);
  static const _border = Color(0xFFE2E8F0);
  static const _warnBg = Color(0xFFFFF7E6);
  static const _warnFg = Color(0xFF8A5A00);
  static const _shimmerBase = Color(0xFFE7ECF5);
  static const _shimmerHighlight = Color(0xFFF6F8FC);

  /// Насколько белая панель с текстом наезжает на фото (телефон).
  static const _sheetOverlap = 24.0;

  bool _isFavorite = false;
  bool _sellerBlocked = false;
  String? _resolvedSellerName;
  int? _listingCategoryId;

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => PagpageModel());
    _listingFuture = _loadListing();
    _recommendationsFuture = _loadRecommendations();
    _loadFavoriteState();
  }

  Future<List<ListingsRow>> _loadRecommendations() async {
    final excludeId = widget.idproductpage;

    try {
      final recData = await SupaFlow.client
          .from('recommendations')
          .select('listing_id, sort_order')
          .eq('is_active', true)
          .order('sort_order', ascending: true)
          .limit(5) as List;

      if (recData.isNotEmpty) {
        final orderedIds = <String>[];
        final sortOrder = <String, int>{};

        for (final row in recData) {
          final id = row['listing_id']?.toString();
          if (id == null || id.isEmpty || id == excludeId) {
            continue;
          }
          orderedIds.add(id);
          sortOrder[id] = row['sort_order'] as int? ?? 0;
        }

        if (orderedIds.isNotEmpty) {
          final listings = await ListingsTable().queryRows(
            queryFn: (q) => q.inFilter('id', orderedIds),
          );

          listings.sort((a, b) {
            final aOrder = sortOrder[a.id] ?? 999;
            final bOrder = sortOrder[b.id] ?? 999;
            return aOrder.compareTo(bOrder);
          });

          final blocked = await ModerationService.getBlockedUserIds();
          final filtered = blocked.isEmpty
              ? listings
              : listings.where((row) {
                  final userId = row.userId;
                  return userId == null ||
                      userId.isEmpty ||
                      !blocked.contains(userId);
                }).toList();

          // Все рекомендованные удалены/скрыты — ниже покажем свежие.
          if (filtered.isNotEmpty) return filtered.take(4).toList();
        }
      }
    } catch (_) {}

    try {
      return await ListingsTable()
          .queryRows(
        queryFn: (q) =>
            q.neq('id', excludeId).order('created_at', ascending: false),
        limit: 8,
      )
          .then((rows) async {
        final blocked = await ModerationService.getBlockedUserIds();
        if (blocked.isEmpty) {
          return rows.take(4).toList();
        }
        return rows
            .where((row) {
              final userId = row.userId;
              return userId == null ||
                  userId.isEmpty ||
                  !blocked.contains(userId);
            })
            .take(4)
            .toList();
      });
    } catch (_) {
      return [];
    }
  }

  /// Ошибка сети или таймаут → исключение (экран «Не удалось загрузить»),
  /// а не null (это значит «Объявление не найдено»).
  Future<ListingsRow?> _loadListing() async {
    List<ListingsRow> rows;
    try {
      rows = await ListingsTable()
          .querySingleRow(
            queryFn: (q) => q.eqOrNull('id', widget.idproductpage),
          )
          .timeout(_loadTimeout);
    } on PostgrestException catch (e) {
      // id не в формате uuid (битая ссылка/пуш) — это «не найдено»,
      // а не ошибка сети: «Повторить» тут не поможет.
      if (e.code == '22P02') return null;
      rethrow;
    }
    final listing = rows.isNotEmpty ? rows.first : null;
    final hasUserName = listing?.userName?.trim().isNotEmpty ?? false;
    final userId = listing?.userId;
    // Имя продавца — мелочь: догружаем отдельно, страницу не задерживаем.
    if (!hasUserName && userId != null && userId.isNotEmpty) {
      unawaited(_loadSellerName(userId));
    }
    if (userId != null && userId.isNotEmpty) {
      try {
        _sellerBlocked = await ModerationService.isUserBlocked(userId)
            .timeout(const Duration(seconds: 5));
      } catch (e) {
        debugPrint('block check failed: $e');
      }
    }
    if (listing != null) {
      _listingCategoryId = listing.categoryId;
      final listingId = (listing.id ?? widget.idproductpage).trim();
      if (listingId.isNotEmpty) {
        AnalyticsService.trackListingView(
          listingId: listingId,
          categoryId: listing.categoryId,
          source: widget.source,
        );
        CategoryInterests.noteListingView(
          listingId: listingId,
          categoryId: listing.categoryId,
        );
      }
    }
    return listing;
  }

  Future<void> _loadSellerName(String userId) async {
    try {
      final sellerRows = await UserTable()
          .querySingleRow(queryFn: (q) => q.eqOrNull('id', userId))
          .timeout(_loadTimeout);
      if (sellerRows.isNotEmpty && mounted) {
        setState(() => _resolvedSellerName = sellerRows.first.name);
      }
    } catch (e) {
      debugPrint('seller name load failed: $e');
    }
  }

  void _retryLoad() {
    HapticFeedback.lightImpact();
    // «Рекомендуем» тоже перезапрашиваем: без сети он мог прийти пустым.
    setState(() {
      _listingFuture = _loadListing();
      _recommendationsFuture = _loadRecommendations();
    });
  }

  Future<void> _loadFavoriteState() async {
    final isFavorite = await FavoritesService.isFavorite(widget.idproductpage);
    if (mounted) {
      setState(() => _isFavorite = isFavorite);
    }
  }

  Future<void> _toggleFavorite() async {
    final nowFavorite = await FavoritesService.toggle(widget.idproductpage);
    HapticFeedback.lightImpact();
    if (nowFavorite) {
      CategoryInterests.recordStrong(_listingCategoryId);
    }
    if (mounted) {
      setState(() => _isFavorite = nowFavorite);
    }
  }

  /// Для tel:/wa.me: +7 и 8… → 7…, +996… без подмены на российский код.
  String _normalizedPhone(String raw) => phoneDialDigits(raw);

  /// Открывает звонилку/WhatsApp. Если не вышло (iPad, нет приложения) —
  /// копирует номер и говорит об этом, а не молчит.
  Future<void> _launchOrCopy(
    Uri uri,
    String phone, {
    LaunchMode mode = LaunchMode.platformDefault,
  }) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: mode);
    } catch (e) {
      debugPrint('launch failed: $e');
    }
    if (opened || !mounted) return;
    final number = '+${_normalizedPhone(phone)}';
    await Clipboard.setData(ClipboardData(text: number));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Text(FFLocalizations.of(context).getVariableText(
        ruText: 'Не удалось открыть. Номер $number скопирован',
        kyText: 'Ачылган жок. Номер көчүрүлдү: $number',
      )),
    ));
  }

  Future<void> _call(String phone) {
    AnalyticsService.track('contact_tap', {
      'channel': 'phone',
      'listing_id': widget.idproductpage,
      'source': widget.source ?? 'unknown',
    });
    CategoryInterests.recordStrong(_listingCategoryId);
    return _launchOrCopy(
      Uri(scheme: 'tel', path: '+${_normalizedPhone(phone)}'),
      phone,
    );
  }

  Future<void> _openWhatsApp(String phone) {
    AnalyticsService.track('contact_tap', {
      'channel': 'whatsapp',
      'listing_id': widget.idproductpage,
      'source': widget.source ?? 'unknown',
    });
    CategoryInterests.recordStrong(_listingCategoryId);
    return _launchOrCopy(
      Uri.parse('https://wa.me/${_normalizedPhone(phone)}'),
      phone,
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _shareListing(ListingsRow listing,
      [BuildContext? buttonContext]) async {
    AnalyticsService.track('share_tap', {
      'listing_id': listing.id ?? widget.idproductpage,
      'source': 'listing',
    });
    CategoryInterests.recordStrong(listing.categoryId);
    final title = valueOrDefault<String>(
        listing.title, FFLocalizations.of(context).getText('c5j5d6pi'));
    // Без цены — делимся просто названием (как в карточке ленты).
    final price = isNegotiatedPrice(listing.price)
        ? ''
        : formatListingPriceLabel(context, listing.price);

    Rect? originRect;
    final targetContext = buttonContext ?? context;
    try {
      final box = targetContext.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize && !box.size.isEmpty) {
        originRect = box.localToGlobal(Offset.zero) & box.size;
      }
    } catch (_) {}

    if (originRect == null || originRect.isEmpty) {
      final media = MediaQuery.sizeOf(context);
      originRect = Rect.fromCenter(
        center: Offset(media.width / 2, media.height / 3),
        width: 48,
        height: 48,
      );
    }

    try {
      await SharePlus.instance.share(
        ShareParams(
          // Теперь со ссылкой: друг может сразу нажать и открыть/скачать.
          text: ekbListingShareText(
            title: title,
            price: price,
            listingId: listing.id ?? widget.idproductpage,
            description: listing.description,
          ),
          sharePositionOrigin: originRect,
        ),
      );
    } catch (e) {
      debugPrint('Share error: $e');
    }
  }

  bool get _isLoggedIn => currentUserUid.isNotEmpty;

  void _requireLoginSnack() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          FFLocalizations.of(context).getVariableText(
            ruText: 'Войдите в аккаунт, чтобы заблокировать пользователя',
            kyText: 'Колдонуучуну бөгөттөө үчүн аккаунтка кириңиз',
          ),
        ),
      ),
    );
  }

  Future<void> _showModerationSheet(ListingsRow listing) async {
    final sellerId = listing.userId?.trim() ?? '';
    final isOwnListing = sellerId.isNotEmpty && sellerId == currentUserUid;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(Icons.flag_outlined, color: _text),
                  title: Text(
                    FFLocalizations.of(context).getText('modreport'),
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: _text,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _showReportReasons(listing);
                  },
                ),
                if (!isOwnListing && sellerId.isNotEmpty && !_sellerBlocked)
                  ListTile(
                    leading: const Icon(Icons.block_rounded,
                        color: Color(0xFFDC2626)),
                    title: Text(
                      FFLocalizations.of(context).getText('modblock'),
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFDC2626),
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      if (!_isLoggedIn) {
                        _requireLoginSnack();
                        return;
                      }
                      _confirmBlockSeller(sellerId);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showReportReasons(ListingsRow listing) async {
    const reasons = <(String, String)>[
      ('spam', 'modrsn01'),
      ('fraud', 'modrsn02'),
      ('prohibited', 'modrsn03'),
      ('offensive', 'modrsn04'),
      ('other', 'modrsn05'),
    ];

    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: _border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  FFLocalizations.of(context).getText('modrsnttl'),
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _text,
                  ),
                ),
                const SizedBox(height: 8),
                ...reasons.map(
                  (item) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      FFLocalizations.of(context).getText(item.$2),
                      style: GoogleFonts.inter(fontSize: 14, color: _text),
                    ),
                    onTap: () => Navigator.pop(sheetContext, item.$1),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selected == null || !mounted) {
      return;
    }

    try {
      await ModerationService.reportListing(
        listingId: listing.id ?? widget.idproductpage,
        reason: selected,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(FFLocalizations.of(context).getText('modrepsok')),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(FFLocalizations.of(context).getText('modreperr')),
        ),
      );
    }
  }

  Future<void> _confirmBlockSeller(String sellerId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(FFLocalizations.of(context).getText('modblktit')),
        content: Text(FFLocalizations.of(context).getText('modblkmsg')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(FFLocalizations.of(context).getText('mlcancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              FFLocalizations.of(context).getText('modblock'),
              style: const TextStyle(color: Color(0xFFDC2626)),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) {
      return;
    }

    try {
      await ModerationService.blockUser(sellerId);
      if (!mounted) return;
      setState(() => _sellerBlocked = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(FFLocalizations.of(context).getText('modblksok')),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(FFLocalizations.of(context).getText('modblkerr')),
        ),
      );
    }
  }

  void _openFullscreenMedia(
    List<_ListingMedia> media,
    int initialIndex,
    int? categoryId,
  ) {
    // Нет медиа — не открываем чёрный экран с той же заглушкой.
    if (media.isEmpty) return;
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder: (context, animation, __) => FadeTransition(
          opacity: animation,
          child: _FullscreenMediaViewer(
            media: media,
            initialIndex: initialIndex,
            categoryId: categoryId,
          ),
        ),
      ),
    );
  }

  /// Медиа объявления: видео (если есть), затем фото. Листаются свайпом,
  /// с точками внизу. Нажатие открывает слайд на весь экран.
  Widget _listingPhotos(ListingsRow listing) {
    final media = _listingMediaItems(listing);
    if (media.isEmpty) {
      return Hero(
        tag: 'listing-image-${listing.id}',
        child: _heroImage(null, listing.categoryId),
      );
    }
    if (media.length == 1) {
      final item = media.first;
      final slide = item.isVideo
          ? _NetworkVideoSlide(
              url: item.url,
              posterUrl: item.posterUrl,
              fit: BoxFit.cover,
              interactive: false,
            )
          : _heroImage(item.url, listing.categoryId);
      return GestureDetector(
        onTap: () => _openFullscreenMedia(media, 0, listing.categoryId),
        child: item.isVideo
            ? slide
            : Hero(
                tag: 'listing-image-${listing.id}',
                child: slide,
              ),
      );
    }
    return _MediaGallery(
      media: media,
      heroTag: 'listing-image-${listing.id}',
      imageBuilder: (url) => _heroImage(url, listing.categoryId),
      onOpen: (index) =>
          _openFullscreenMedia(media, index, listing.categoryId),
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _model.dispose();
    super.dispose();
  }

  Widget _placeholderImage(int? categoryId) =>
      EkbNoPhoto(categoryId: categoryId);

  /// Фото шириной в экран: декодировать оригинал с камеры (4000 px) незачем.
  int get _screenCacheWidth =>
      (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context))
          .round();

  Widget _heroImage(String? imageUrl, int? categoryId) {
    if (imageUrl == null || imageUrl.isEmpty) {
      return _placeholderImage(categoryId);
    }
    return CachedNetworkImage(
      imageUrl: imageUrl,
      cacheManager: EkbImageCacheManager.instance,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      memCacheWidth: _screenCacheWidth,
      fadeInDuration: const Duration(milliseconds: 200),
      // Пока грузится полное фото — уменьшенное из кэша ленты, без серого экрана.
      placeholder: (_, __) => CachedNetworkImage(
        imageUrl: ekbStorageThumbUrl(imageUrl),
        cacheManager: EkbImageCacheManager.instance,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        fadeInDuration: Duration.zero,
        placeholder: (_, __) => Container(color: const Color(0xFFE2E8F0)),
        errorWidget: (_, __, ___) =>
            Container(color: const Color(0xFFE2E8F0)),
      ),
      errorWidget: (_, __, ___) => _placeholderImage(categoryId),
    );
  }

  Widget _circleIconButton({
    required IconData icon,
    required VoidCallback onTap,
    Color background = const Color(0x59000000),
    Color foreground = Colors.white,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: background, shape: BoxShape.circle),
        child: Icon(icon, color: foreground, size: 20),
      ),
    );
  }

  Widget _topActionsBar(BuildContext context, ListingsRow? listing) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _circleIconButton(
              icon: Icons.arrow_back_rounded,
              onTap: () => context.safePop(),
            ),
            Row(
              children: [
                if (listing != null) ...[
                  _circleIconButton(
                    icon: Icons.flag_outlined,
                    onTap: () => _showModerationSheet(listing),
                  ),
                  const SizedBox(width: 8),
                  Builder(
                    builder: (btnCtx) => _circleIconButton(
                      icon: Icons.ios_share_rounded,
                      onTap: () => _shareListing(listing, btnCtx),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                _circleIconButton(
                  icon: _isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  foreground:
                      _isFavorite ? const Color(0xFFFF4D67) : Colors.white,
                  onTap: _toggleFavorite,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _newBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF16A34A),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        FFLocalizations.of(context).getText('newbadge01' /* Новое */),
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _sectionCard({required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: GoogleFonts.inter(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: _text,
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(fontSize: 13, color: _text3),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.left,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w400,
                color: _text,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sellerCard(ListingsRow listing) {
    final name = valueOrDefault<String>(
      valueOrDefault<String>(listing.userName, _resolvedSellerName ?? ''),
      FFLocalizations.of(context).getText('pguser01'),
    );
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : '?';
    return _sectionCard(
      children: [
        Row(
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: _blue,
                shape: BoxShape.circle,
              ),
              child: Text(
                initial,
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    FFLocalizations.of(context)
                        .getText('sellerlbl1' /* Продавец */),
                    style: GoogleFonts.inter(fontSize: 12, color: _text3),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _shimmerBox({
    required double width,
    required double height,
    BorderRadius? borderRadius,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: _shimmerBase,
        borderRadius: borderRadius ?? BorderRadius.circular(8),
      ),
    ).animate(onPlay: (c) => c.repeat()).shimmer(
          duration: 1200.ms,
          color: _shimmerHighlight,
        );
  }

  Widget _loadingSkeleton(BuildContext context, {bool isTablet = false}) {
    if (isTablet) {
      return Center(
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: EkbBreakpoints.maxDetailWidth),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: _shimmerBox(
                    width: double.infinity,
                    height: 380,
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  flex: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _shimmerBox(width: 260, height: 26),
                      const SizedBox(height: 16),
                      _shimmerBox(width: 140, height: 36),
                      const SizedBox(height: 24),
                      _shimmerBox(width: double.infinity, height: 180),
                      const SizedBox(height: 16),
                      _shimmerBox(width: double.infinity, height: 100),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final preview = widget.previewImg;
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (preview != null && preview.isNotEmpty)
            SizedBox(
              width: double.infinity,
              // Та же высота, что у фото в готовой странице — без прыжка.
              height: (MediaQuery.of(context).size.height * 0.38)
                  .clamp(260.0, 380.0),
              child: Hero(
                tag: 'listing-image-${widget.idproductpage}',
                child: CachedNetworkImage(
                  imageUrl: preview,
                  cacheManager: EkbImageCacheManager.instance,
                  fit: BoxFit.cover,
                  memCacheWidth: _screenCacheWidth,
                  fadeInDuration: Duration.zero,
                  placeholder: (_, __) =>
                      Container(color: const Color(0xFFE2E8F0)),
                  errorWidget: (_, __, ___) =>
                      Container(color: const Color(0xFFE2E8F0)),
                ),
              ),
            )
          else
            _shimmerBox(
              width: double.infinity,
              height: MediaQuery.of(context).size.height * 0.36,
              borderRadius: BorderRadius.zero,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ((widget.previewTitle ?? '').trim().isNotEmpty)
                  Text(
                    widget.previewTitle!.trim(),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: _text,
                      height: 1.3,
                    ),
                  )
                else
                  _shimmerBox(width: 220, height: 20),
                const SizedBox(height: 10),
                if ((widget.previewPrice ?? '').trim().isNotEmpty)
                  Text(
                    widget.previewPrice!.trim(),
                    style: GoogleFonts.inter(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: _blue,
                      letterSpacing: -0.5,
                    ),
                  )
                else
                  _shimmerBox(width: 120, height: 26),
                const SizedBox(height: 16),
                _shimmerBox(width: double.infinity, height: 140),
                const SizedBox(height: 12),
                _shimmerBox(width: double.infinity, height: 100),
                const SizedBox(height: 16),
                _shimmerBox(width: double.infinity, height: 52),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Нет связи / сервер долго не отвечает — отдельно от «не найдено».
  Widget _loadErrorView(BuildContext context) {
    final l10n = FFLocalizations.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.wifi_off_rounded, size: 56, color: _text3),
            const SizedBox(height: 16),
            Text(
              l10n.getVariableText(
                ruText: 'Не удалось загрузить',
                kyText: 'Жүктөлгөн жок',
              ),
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.getVariableText(
                ruText: 'Проверьте интернет и попробуйте ещё раз',
                kyText: 'Интернетти текшерип, кайра аракет кылыңыз',
              ),
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 13, color: _text3),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: _retryLoad,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                ),
                child: Text(
                  l10n.getVariableText(ruText: 'Повторить', kyText: 'Кайталоо'),
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _notFoundView(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.search_off_rounded,
              size: 56,
              color: _text3,
            ),
            const SizedBox(height: 16),
            Text(
              FFLocalizations.of(context)
                  .getText('notfound01' /* Объявление не найдено */),
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              FFLocalizations.of(context).getText(
                  'notfound02' /* Возможно, оно было удалено или снято с публикации */),
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 13, color: _text3),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: () => context.safePop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                ),
                child: Text(
                  FFLocalizations.of(context).getText('notfound03' /* Назад */),
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Плашка «Подпись: значение» с иконкой.
  Widget _infoChip(IconData icon, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: _text2),
          const SizedBox(width: 6),
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: const TextStyle(color: _text3),
                  ),
                  TextSpan(text: value),
                ],
              ),
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: _text2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sellerRow(ListingsRow listing) {
    final name = valueOrDefault<String>(
      valueOrDefault<String>(listing.userName, _resolvedSellerName ?? ''),
      FFLocalizations.of(context).getText('pguser01'),
    );
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : '?';
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: _blue,
            shape: BoxShape.circle,
          ),
          child: Text(
            initial,
            style: GoogleFonts.inter(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _text,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                FFLocalizations.of(context)
                    .getText('sellerlbl1' /* Продавец */),
                style: GoogleFonts.inter(fontSize: 12, color: _text3),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Кнопки «Позвонить» и «WhatsApp» пополам.
  Widget _contactButtons(String phone, {Key? key}) {
    return Row(
      key: key,
      children: [
        Expanded(
          child: SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              onPressed: () => _call(phone),
              icon: const Icon(Icons.call_rounded, size: 20),
              label: Text(
                FFLocalizations.of(context).getText('7l64c59t' /* Позвонить */),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              onPressed: () => _openWhatsApp(phone),
              icon: const Icon(Icons.chat_bubble_rounded, size: 18),
              label: Text(
                FFLocalizations.of(context).getText('whatsapp1' /* WhatsApp */),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: _green,
                backgroundColor: Colors.white,
                side: const BorderSide(color: _green, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _blockedNote() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Text(
        FFLocalizations.of(context).getText('modblknote'),
        style: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF991B1B),
        ),
      ),
    );
  }

  /// Продавец и кнопки связи в одной рамке.
  Widget _dealCard(ListingsRow listing, String phone) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          _sellerRow(listing),
          if (_sellerBlocked) ...[
            const SizedBox(height: 12),
            _blockedNote(),
          ] else if (phone.isNotEmpty) ...[
            const SizedBox(height: 12),
            _contactButtons(phone),
          ],
        ],
      ),
    );
  }

  Widget _safetyNotice() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _warnBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.shield_outlined, size: 20, color: _warnFg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              FFLocalizations.of(context).getText('pgsafe01'),
              style: GoogleFonts.inter(
                fontSize: 13,
                color: _warnFg,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _recommendationsSection({bool framed = true}) {
    return FutureBuilder<List<ListingsRow>>(
      future: _recommendationsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }

        // Сразу после «Заблокировать» убираем его объявления и отсюда.
        final blocked = ModerationService.blockedIdsNow;
        final items = (snapshot.data ?? const <ListingsRow>[])
            .where((row) => !blocked.contains(row.userId ?? ''))
            .toList();
        if (items.isEmpty) {
          return const SizedBox.shrink();
        }

        final grid = GridView.builder(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: EkbBreakpoints.listingGridDelegate(
            maxCrossAxisExtent: 220.0,
            mainAxisExtent: EkbListingCard.gridExtent(context),
          ),
          itemBuilder: (context, index) =>
              EkbListingCard.fromListingsRow(items[index], source: 'similar'),
        );
        final title = _sectionTitle(
          FFLocalizations.of(context).getText('pgrec1'),
        );

        if (!framed) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Divider(height: 1, color: _border),
              const SizedBox(height: 16),
              title,
              const SizedBox(height: 12),
              grid,
            ],
          );
        }

        return _sectionCard(
          children: [
            title,
            const Divider(height: 20, color: _border),
            grid,
          ],
        );
      },
    );
  }

  Widget _tabletTopBar(BuildContext context, ListingsRow? listing) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          InkWell(
            onTap: () => context.safePop(),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.arrow_back_rounded, size: 20, color: _text),
                  const SizedBox(width: 8),
                  Text(
                    FFLocalizations.of(context)
                        .getText('notfound03' /* Назад */),
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _text,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Row(
            children: [
              if (listing != null) ...[
                _circleIconButton(
                  icon: Icons.flag_outlined,
                  background: Colors.white,
                  foreground: _text2,
                  onTap: () => _showModerationSheet(listing),
                ),
                const SizedBox(width: 8),
                Builder(
                  builder: (btnCtx) => _circleIconButton(
                    icon: Icons.ios_share_rounded,
                    background: Colors.white,
                    foreground: _text2,
                    onTap: () => _shareListing(listing, btnCtx),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              _circleIconButton(
                icon: _isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                background: Colors.white,
                foreground: _isFavorite ? const Color(0xFFFF4D67) : _text2,
                onTap: _toggleFavorite,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTabletLayout(
    BuildContext context,
    ListingsRow listing,
    String phone,
    String publishedAt,
    bool isNew,
  ) {
    return Center(
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: EkbBreakpoints.maxDetailWidth),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 48),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _tabletTopBar(context, listing),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Stack(
                            children: [
                              AspectRatio(
                                aspectRatio: 1.15,
                                child: _listingPhotos(listing),
                              ),
                              if (isNew)
                                Positioned(
                                  right: 16,
                                  bottom: 16,
                                  child: _newBadge(),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _sellerCard(listing),
                        const SizedBox(height: 16),
                        if (_sellerBlocked)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(14),
                              border:
                                  Border.all(color: const Color(0xFFFECACA)),
                            ),
                            child: Text(
                              FFLocalizations.of(context).getText('modblknote'),
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: const Color(0xFF991B1B),
                              ),
                            ),
                          )
                        else if (phone.isNotEmpty)
                          _contactButtons(phone),
                      ],
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _sectionCard(
                          children: [
                            Text(
                              valueOrDefault<String>(
                                listing.title,
                                FFLocalizations.of(context).getText('c5j5d6pi'),
                              ),
                              style: GoogleFonts.inter(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: _text,
                                height: 1.25,
                              ),
                            ),
                            // Нет цены — строку не показываем, как в ленте.
                            if (!isNegotiatedPrice(listing.price)) ...[
                              const SizedBox(height: 12),
                              Text(
                                formatListingPriceLabel(
                                    context, listing.price),
                                style: GoogleFonts.inter(
                                  fontSize: 32,
                                  fontWeight: FontWeight.w800,
                                  color: _blue,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 16),
                        _sectionCard(
                          children: [
                            _sectionTitle(
                              FFLocalizations.of(context)
                                  .getText('auncdw0p' /* Информация */),
                            ),
                            const Divider(height: 20, color: _border),
                            _infoRow(
                              FFLocalizations.of(context)
                                  .getText('au4pejr1' /* категория */),
                              valueOrDefault<String>(
                                listing.categoryName,
                                FFLocalizations.of(context).getText('pgno01'),
                              ),
                            ),
                            const Divider(height: 1, color: _border),
                            _infoRow(
                              FFLocalizations.of(context)
                                  .getText('z3v0tnuw' /* адрес */),
                              valueOrDefault<String>(
                                listing.city,
                                FFLocalizations.of(context).getText('pgno01'),
                              ),
                            ),
                            const Divider(height: 1, color: _border),
                            _infoRow(
                              FFLocalizations.of(context)
                                  .getText('jo0q04xo' /* контакты */),
                              _sellerBlocked
                                  ? FFLocalizations.of(context)
                                      .getText('modhidden')
                                  : valueOrDefault<String>(
                                      phone,
                                      FFLocalizations.of(context)
                                          .getText('pgno01'),
                                    ),
                            ),
                            const Divider(height: 1, color: _border),
                            _infoRow(
                              FFLocalizations.of(context)
                                  .getText('ns1xslou' /* дата публикации */),
                              publishedAt,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _sectionCard(
                children: [
                  _sectionTitle(
                    FFLocalizations.of(context)
                        .getText('9vvhfb6t' /* Описание */),
                  ),
                  const Divider(height: 20, color: _border),
                  Text(
                    valueOrDefault<String>(
                      listing.description,
                      FFLocalizations.of(context).getText('pgempty1'),
                    ),
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      color: _text2,
                      height: 1.6,
                    ),
                  ),
                ],
              ),
              if (kCommentsEnabled) ...[
                const SizedBox(height: 20),
                _sectionCard(children: [
                  CommentsSection(
                    listingId: listing.id ?? widget.idproductpage,
                    sellerId: listing.userId ?? '',
                  ),
                ]),
              ],
              const SizedBox(height: 24),
              _recommendationsSection(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileLayout(
    BuildContext context,
    ListingsRow listing,
    double heroHeight,
    String phone,
    String publishedAt,
    bool isNew,
  ) {
    final noValue = FFLocalizations.of(context).getText('pgno01');

    return Stack(
      children: [
        SingleChildScrollView(
          controller: _scrollController,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: heroHeight,
                    child: _listingPhotos(listing),
                  ),
                  if (isNew)
                    Positioned(
                      right: 14,
                      bottom: _sheetOverlap + 12,
                      child: _newBadge(),
                    ),
                  _topActionsBar(context, listing),
                ],
              ),
              Transform.translate(
                offset: const Offset(0, -_sheetOverlap),
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(
                    18,
                    10,
                    18,
                    32 + MediaQuery.of(context).padding.bottom,
                  ),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                            color: _border,
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        valueOrDefault<String>(
                          listing.title,
                          FFLocalizations.of(context).getText('c5j5d6pi'),
                        ),
                        style: GoogleFonts.inter(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: _text,
                          height: 1.3,
                        ),
                      ),
                      // Нет цены — строку не показываем, как в ленте.
                      if (!isNegotiatedPrice(listing.price)) ...[
                        const SizedBox(height: 8),
                        Text(
                          formatListingPriceLabel(context, listing.price),
                          style: GoogleFonts.inter(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: _blue,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _infoChip(
                            Icons.sell_outlined,
                            FFLocalizations.of(context).getText('pgcat02'),
                            valueOrDefault<String>(
                                listing.categoryName, noValue),
                          ),
                          _infoChip(
                            Icons.location_on_outlined,
                            FFLocalizations.of(context).getText('pgaddr02'),
                            valueOrDefault<String>(listing.city, noValue),
                          ),
                          _infoChip(
                            Icons.schedule_rounded,
                            FFLocalizations.of(context).getText('pgdate02'),
                            publishedAt,
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Divider(height: 1, color: _border),
                      const SizedBox(height: 16),
                      _sectionTitle(
                        FFLocalizations.of(context).getText('pgdesc02'),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        valueOrDefault<String>(
                          listing.description,
                          FFLocalizations.of(context).getText('pgempty1'),
                        ),
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          color: _text2,
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _dealCard(listing, phone),
                      const SizedBox(height: 16),
                      _safetyNotice(),
                      if (kCommentsEnabled) ...[
                        const SizedBox(height: 20),
                        CommentsSection(
                          listingId: listing.id ?? widget.idproductpage,
                          sellerId: listing.userId ?? '',
                        ),
                      ],
                      const SizedBox(height: 16),
                      _recommendationsSection(framed: false),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final heroHeight =
        (MediaQuery.of(context).size.height * 0.38).clamp(260.0, 380.0);

    return GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
        FocusManager.instance.primaryFocus?.unfocus();
      },
      child: Scaffold(
        key: scaffoldKey,
        backgroundColor: _bg,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final isTablet = EkbBreakpoints.isTabletWidth(constraints.maxWidth);

            return FutureBuilder<ListingsRow?>(
              future: _listingFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return Stack(
                    children: [
                      _loadingSkeleton(context, isTablet: isTablet),
                      if (!isTablet)
                        _topActionsBar(context, null)
                      else
                        SafeArea(child: _tabletTopBar(context, null)),
                    ],
                  );
                }

                if (snapshot.hasError) {
                  return Stack(
                    children: [
                      _loadErrorView(context),
                      if (!isTablet)
                        _topActionsBar(context, null)
                      else
                        SafeArea(child: _tabletTopBar(context, null)),
                    ],
                  );
                }

                final listing = snapshot.data;
                if (listing == null) {
                  return Stack(
                    children: [
                      _notFoundView(context),
                      if (!isTablet)
                        _topActionsBar(context, null)
                      else
                        SafeArea(child: _tabletTopBar(context, null)),
                    ],
                  );
                }

                final phone = listing.phonnumber ?? '';
                final created = listing.createdAt;
                final publishedAt = created != null
                    ? dateTimeFormat(
                        // Год показываем, если объявление не этого года —
                        // иначе старое выглядело свежим.
                        created.year == DateTime.now().year
                            ? 'd MMM, HH:mm'
                            : 'd MMM y, HH:mm',
                        created,
                        locale: FFLocalizations.of(context).languageCode,
                      )
                    : FFLocalizations.of(context).getText('pgno01');
                final isNew = listing.createdAt != null &&
                    DateTime.now().difference(listing.createdAt!).inDays < 3;

                if (isTablet) {
                  return SafeArea(
                    child: _buildTabletLayout(
                      context,
                      listing,
                      phone,
                      publishedAt,
                      isNew,
                    ),
                  );
                }

                return _buildMobileLayout(
                  context,
                  listing,
                  heroHeight,
                  phone,
                  publishedAt,
                  isNew,
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Медиа на весь экран; фото с зумом, видео с play/pause.
class _FullscreenMediaViewer extends StatefulWidget {
  const _FullscreenMediaViewer({
    required this.media,
    this.initialIndex = 0,
    this.categoryId,
  });

  final List<_ListingMedia> media;
  final int initialIndex;
  final int? categoryId;

  @override
  State<_FullscreenMediaViewer> createState() => _FullscreenMediaViewerState();
}

class _FullscreenMediaViewerState extends State<_FullscreenMediaViewer> {
  late final PageController _controller =
      PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  /// Зум у каждого фото свой. Пока фото увеличено, листание выключено —
  /// иначе увеличенное фото нельзя было подвинуть вбок.
  final Map<int, TransformationController> _zoom = {};
  bool _zoomed = false;

  TransformationController _zoomOf(int i) =>
      _zoom.putIfAbsent(i, () => TransformationController());

  @override
  void dispose() {
    _controller.dispose();
    for (final c in _zoom.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _noPhoto() => SizedBox(
        width: 320,
        height: 240,
        child: EkbNoPhoto(categoryId: widget.categoryId),
      );

  Widget _photo(String url, int i) => Center(
        child: InteractiveViewer(
          transformationController: _zoomOf(i),
          onInteractionEnd: (_) {
            final zoomed = _zoomOf(i).value.getMaxScaleOnAxis() > 1.01;
            if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
          },
          minScale: 1,
          maxScale: 4,
          child: url.isEmpty
              ? _noPhoto()
              : CachedNetworkImage(
                  imageUrl: url,
                  cacheManager: EkbImageCacheManager.instance,
                  fit: BoxFit.contain,
                  // С запасом под зум, но не оригинал с камеры целиком.
                  memCacheWidth: (MediaQuery.sizeOf(context).width *
                          MediaQuery.devicePixelRatioOf(context) *
                          2)
                      .round(),
                  errorWidget: (_, __, ___) => _noPhoto(),
                ),
        ),
      );

  Widget _slide(_ListingMedia item, int i) {
    if (item.isVideo) {
      return _NetworkVideoSlide(
        url: item.url,
        posterUrl: item.posterUrl,
        fit: BoxFit.contain,
        active: i == _index,
        autoplay: i == _index,
        interactive: true,
      );
    }
    return _photo(item.url, i);
  }

  @override
  Widget build(BuildContext context) {
    final media = widget.media;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          if (media.length <= 1)
            _slide(media.isEmpty ? const _ListingMedia.photo('') : media.first, 0)
          else
            PageView.builder(
              controller: _controller,
              itemCount: media.length,
              physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
              onPageChanged: (i) => setState(() {
                _index = i;
                _zoomed = false;
                for (final c in _zoom.values) {
                  c.value = Matrix4.identity();
                }
              }),
              itemBuilder: (_, i) => _slide(media[i], i),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: InkWell(
                onTap: () => Navigator.of(context).pop(),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
          if (media.length > 1)
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    '${_index + 1} / ${media.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Несколько медиа на странице объявления: листаются свайпом, точки внизу.
/// Hero-анимация из ленты — только у первого фото (обложки).
class _MediaGallery extends StatefulWidget {
  const _MediaGallery({
    required this.media,
    required this.heroTag,
    required this.imageBuilder,
    required this.onOpen,
  });

  final List<_ListingMedia> media;
  final String heroTag;
  final Widget Function(String url) imageBuilder;
  final void Function(int index) onOpen;

  @override
  State<_MediaGallery> createState() => _MediaGalleryState();
}

class _MediaGalleryState extends State<_MediaGallery> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = widget.media;
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _controller,
          itemCount: media.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (_, i) {
            final item = media[i];
            final slide = item.isVideo
                ? _NetworkVideoSlide(
                    url: item.url,
                    posterUrl: item.posterUrl,
                    fit: BoxFit.cover,
                    active: i == _index,
                    interactive: false,
                  )
                : widget.imageBuilder(item.url);
            final child = GestureDetector(
              onTap: () => widget.onOpen(i),
              child: slide,
            );
            // Hero только у обложки-фото (первый слайд, если это фото).
            if (i == 0 && !item.isVideo) {
              return Hero(tag: widget.heroTag, child: child);
            }
            return child;
          },
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 40,
          child: IgnorePointer(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < media.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _index ? 18 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: i == _index
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: const [
                        BoxShadow(color: Color(0x40000000), blurRadius: 4),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Сетевое видео с play/pause. На неактивном слайде ставится на паузу.
class _NetworkVideoSlide extends StatefulWidget {
  const _NetworkVideoSlide({
    required this.url,
    this.posterUrl = '',
    this.fit = BoxFit.contain,
    this.active = true,
    this.autoplay = false,
    this.interactive = true,
  });

  final String url;
  final String posterUrl;
  final BoxFit fit;
  final bool active;
  final bool autoplay;

  /// false — только превью (тап обрабатывает родитель, например fullscreen).
  final bool interactive;

  @override
  State<_NetworkVideoSlide> createState() => _NetworkVideoSlideState();
}

class _NetworkVideoSlideState extends State<_NetworkVideoSlide> {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _failed = false;
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final previous = _controller;
    previous?.removeListener(_onTick);
    await previous?.dispose();
    final controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _controller = controller;
    if (mounted) {
      setState(() {
        _ready = false;
        _failed = false;
      });
    }
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(_muted ? 0 : 1);
      if (!mounted || _controller != controller) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onTick);
      setState(() => _ready = true);
      if (widget.active && widget.autoplay) {
        unawaited(controller.play());
      }
    } catch (e) {
      debugPrint('Video init failed: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant _NetworkVideoSlide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      unawaited(_init());
      return;
    }
    final controller = _controller;
    if (controller == null || !_ready) return;
    if (!widget.active && oldWidget.active) {
      controller.pause();
    } else if (widget.active && widget.autoplay && !oldWidget.active) {
      unawaited(controller.play());
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    controller?.removeListener(_onTick);
    controller?.dispose();
    super.dispose();
  }

  void _toggle() {
    final controller = _controller;
    if (controller == null || !_ready) return;
    if (controller.value.isPlaying) {
      controller.pause();
    } else {
      unawaited(controller.play());
    }
    setState(() {});
  }

  Future<void> _toggleMute() async {
    final controller = _controller;
    if (controller == null || !_ready) return;
    _muted = !_muted;
    await controller.setVolume(_muted ? 0 : 1);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return ColoredBox(
        color: const Color(0xFF111111),
        child: Center(
          child: widget.interactive
              ? TextButton(
                  onPressed: _init,
                  child: Text(
                    FFLocalizations.of(context).getVariableText(
                      ruText: 'Повторить',
                      kyText: 'Кайра',
                    ),
                    style: const TextStyle(color: Colors.white),
                  ),
                )
              : const Icon(
                  Icons.videocam_off_outlined,
                  color: Colors.white54,
                  size: 40,
                ),
        ),
      );
    }
    final controller = _controller;
    if (!_ready || controller == null) {
      final hasPoster = widget.posterUrl.isNotEmpty;
      return ColoredBox(
        color: const Color(0xFF111111),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasPoster)
              CachedNetworkImage(
                // Тот же размер, что в карточке, — уже лежит в кэше.
                imageUrl: ekbStorageThumbUrl(widget.posterUrl),
                cacheManager: EkbImageCacheManager.instance,
                fit: widget.fit,
                fadeInDuration: Duration.zero,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            if (hasPoster && !widget.interactive)
              const EkbPlayBadge(size: 68)
            else
              const Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final playing = controller.value.isPlaying;
    final duration = controller.value.duration;
    final position = controller.value.position;
    final progress = duration.inMilliseconds <= 0
        ? 0.0
        : (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
    final content = ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FittedBox(
            fit: widget.fit,
            child: SizedBox(
              width: controller.value.size.width,
              height: controller.value.size.height,
              child: VideoPlayer(controller),
            ),
          ),
          if (!playing)
            const Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0x66000000),
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 44,
                  ),
                ),
              ),
            ),
          if (widget.interactive)
            Positioned(
              left: 12,
              right: 12,
              bottom: 18,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 3,
                      backgroundColor: Colors.white24,
                      color: Colors.white,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      onPressed: _toggleMute,
                      icon: Icon(
                        _muted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    if (!widget.interactive) return content;
    return GestureDetector(
      onTap: _toggle,
      behavior: HitTestBehavior.opaque,
      child: content,
    );
  }
}
