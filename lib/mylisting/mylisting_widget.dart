import '/components/ekb_no_photo.dart';
import '/components/ekb_play_badge.dart';
import 'dart:async';

import '/dbdd/category_block_background.dart';
import '/auth/supabase_auth/auth_util.dart';
import '/backend/supabase/supabase.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/services/ekb_image_cache.dart';
import '/services/ekb_image_url.dart';
import '/services/listing_photos.dart';
import '/services/listing_video.dart';
import '/theme/ekb_breakpoints.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:google_fonts/google_fonts.dart';
import 'mylisting_model.dart';
export 'mylisting_model.dart';

class MylistingWidget extends StatefulWidget {
  const MylistingWidget({
    super.key,
    required this.mylisid,
  });

  final String? mylisid;

  static String routeName = 'mylisting';
  static String routePath = '/mylisting';

  @override
  State<MylistingWidget> createState() => _MylistingWidgetState();
}

class _MylistingWidgetState extends State<MylistingWidget> {
  late MylistingModel _model;

  final scaffoldKey = GlobalKey<ScaffoldState>();

  static const _bg = Color(0xFFF1F4FB);
  static const _blue = Color(0xFF1A56DB);
  static const _text = Color(0xFF0F172A);
  static const _text3 = Color(0xFF94A3B8);
  static const _border = Color(0xFFE2E8F0);
  static const _red = Color(0xFFEF4444);

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => MylistingModel());
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  void _reload() {
    safeSetState(() => _model.requestCompleter = null);
  }

  Future<void> _editListing(String id) async {
    await context.pushNamed(
      CreateListingPageCopyWidget.routeName,
      queryParameters: {
        'editListingId': serializeParam(id, ParamType.String),
      }.withoutNulls,
    );
    _reload();
  }

  Future<void> _deleteListing(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Text(
          FFLocalizations.of(context).getText('mldelttl'),
          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
        content: Text(
          FFLocalizations.of(context).getText('mldelmsg'),
          style: GoogleFonts.inter(color: _text3),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              FFLocalizations.of(context).getText('mlcancel'),
              style:
                  GoogleFonts.inter(color: _text3, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              FFLocalizations.of(context).getText('mldelete'),
              style:
                  GoogleFonts.inter(color: _red, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _deleting) return;

    _deleting = true;
    try {
      ListingsRow? listing;
      try {
        final rows = await ListingsTable()
            .querySingleRow(queryFn: (q) => q.eqOrNull('id', id));
        if (rows.isNotEmpty) listing = rows.first;
      } catch (e) {
        debugPrint('Listing lookup before delete failed: $e');
      }
      await ListingsTable().delete(
        matchingRows: (rows) => rows.eqOrNull('id', id),
      );
      if (listing != null) {
        final urls = <String>{
          ...listingPhotoUrls(listing.img, listing.images),
          if (listingVideoUrl(listing.video).isNotEmpty) ...[
            listingVideoUrl(listing.video),
            listingVideoPosterUrl(listing.video),
          ],
        };
        for (final url in urls) {
          try {
            await deleteSupabaseFileFromPublicUrl(url);
          } catch (e) {
            debugPrint('Listing file delete failed: $e');
          }
        }
      }
    } catch (e) {
      // Раньше ошибка терялась молча: «Удалить» нажали — ничего не произошло.
      debugPrint('Delete listing failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(FFLocalizations.of(context).getVariableText(
            ruText:
                'Не удалось удалить. Проверьте интернет и попробуйте ещё раз',
            kyText:
                'Өчүрүү мүмкүн болбоду. Интернетти текшерип, кайра аракет кылыңыз',
          )),
        ));
      }
    } finally {
      _deleting = false;
    }
    _reload();
  }

  /// Защита от двойного нажатия «Удалить».
  bool _deleting = false;

  Widget _placeholderImage(int? categoryId) =>
      EkbNoPhoto(categoryId: categoryId);

  Widget _listingImage(
    BuildContext context,
    String? imageUrl,
    int? categoryId,
  ) {
    if (imageUrl == null || imageUrl.isEmpty) {
      return _placeholderImage(categoryId);
    }

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final memCacheWidth = (100 * dpr).round();

    final originalUrl = imageUrl;
    final thumbUrl = ekbStorageThumbUrl(originalUrl);

    Widget image(String url, Widget Function() onFail) => CachedNetworkImage(
          imageUrl: url,
          cacheManager: EkbImageCacheManager.instance,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          memCacheWidth: memCacheWidth,
          fadeInDuration: Duration.zero,
          placeholderFadeInDuration: Duration.zero,
          placeholder: (_, __) => Container(color: _border),
          errorWidget: (_, __, ___) => onFail(),
        );

    // Thumb → original → placeholder.
    if (thumbUrl.isEmpty || thumbUrl == originalUrl) {
      return image(originalUrl, () => _placeholderImage(categoryId));
    }
    return image(
      thumbUrl,
      () => image(originalUrl, () => _placeholderImage(categoryId)),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 16),
      ),
    );
  }

  Widget? _moderationBadge(ListingsRow listing) {
    final status = listing.moderationStatus;
    if (status == null || status == 'active') {
      return null;
    }

    final isRemoved = status == 'removed';
    final color = isRemoved ? _red : const Color(0xFFD97706);
    final textKey = isRemoved ? 'mlremoved' : 'mlreview';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        FFLocalizations.of(context).getText(textKey),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: GoogleFonts.inter(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _listingCard(ListingsRow listing) {
    final moderationBadge = _moderationBadge(listing);
    final canEdit = listing.moderationStatus == null ||
        listing.moderationStatus == 'active';
    return InkWell(
      onTap: () => context.pushNamed(
        PagpageWidget.routeName,
        queryParameters: {
          'idproductpage': serializeParam(listing.id, ParamType.String),
          'src': 'my_listings',
        }.withoutNulls,
      ),
      borderRadius: BorderRadius.circular(5),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: _border),
          boxShadow: const [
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
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: 104,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 100,
                height: 104,
                child: EkbVideoCover(
                  imageUrl: listing.img,
                  badgeSize: 34,
                  child:
                      _listingImage(context, listing.img, listing.categoryId),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  valueOrDefault<String>(
                                      listing.title,
                                      FFLocalizations.of(context)
                                          .getText('c5j5d6pi')),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: _text,
                                  ),
                                ),
                              ),
                              if (moderationBadge != null) ...[
                                const SizedBox(width: 6),
                                Flexible(child: moderationBadge),
                              ],
                            ],
                          ),
                          // Нет цены — строку не показываем, как в ленте.
                          if (!isNegotiatedPrice(listing.price)) ...[
                            const SizedBox(height: 4),
                            Text(
                              formatListingPriceLabel(context, listing.price),
                              style: GoogleFonts.inter(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _blue,
                              ),
                            ),
                          ],
                        ],
                      ),
                      Row(
                        children: [
                          if (canEdit) ...[
                            _actionButton(
                              icon: Icons.edit_rounded,
                              color: _blue,
                              onTap: () => _editListing(listing.id!),
                            ),
                            const SizedBox(width: 8),
                          ],
                          _actionButton(
                            icon: Icons.delete_outline_rounded,
                            color: _red,
                            onTap: () => _deleteListing(listing.id!),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return EkbAppBarBackground(
      padding: EdgeInsets.fromLTRB(16, topPad + 14, 20, 16),
      child: Center(
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: EkbBreakpoints.maxHeaderWidth),
          child: Row(
            children: [
              InkWell(
                onTap: () => context.safePop(),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                FFLocalizations.of(context).getText(
                  'wmxh68pv' /* Мои объявления */,
                ),
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: scaffoldKey,
      backgroundColor: _bg,
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            _header(context),
            Expanded(
              child: FutureBuilder<List<ListingsRow>>(
                future:
                    (_model.requestCompleter ??= Completer<List<ListingsRow>>()
                          ..complete(ListingsTable().queryRows(
                            queryFn: (q) => q.eqOrNull(
                              'user_id',
                              currentUserUid,
                            ),
                          )))
                        .future,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    // Без сети раньше здесь бесконечно крутился спиннер.
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              FFLocalizations.of(context).getText('caterr1'),
                              textAlign: TextAlign.center,
                              style: GoogleFonts.inter(
                                color: _text3,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: _reload,
                              child: Text(FFLocalizations.of(context)
                                  .getText('srchret1')),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(_blue),
                      ),
                    );
                  }

                  final listings = List<ListingsRow>.from(snapshot.data!)
                    ..sort((a, b) {
                      final aDate = a.createdAt ?? DateTime(0);
                      final bDate = b.createdAt ?? DateTime(0);
                      return bDate.compareTo(aDate);
                    });

                  if (listings.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          FFLocalizations.of(context).getText('mlempty'),
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            color: _text3,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    );
                  }

                  return Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                          maxWidth: EkbBreakpoints.maxListWidth),
                      child: ListView.separated(
                        scrollCacheExtent: ScrollCacheExtent.pixels(600),
                        padding: const EdgeInsets.all(16),
                        itemCount: listings.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) =>
                            _listingCard(listings[index]),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
