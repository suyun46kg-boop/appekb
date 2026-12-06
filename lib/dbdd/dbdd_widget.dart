import '/backend/api_requests/api_calls.dart';
import '/backend/supabase/supabase.dart';
import '/components/ekb_listing_card.dart';
import '/components/interest_strip.dart';
import '/components/shimmer_widgets.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/services/ekb_image_cache.dart';
import '/services/shops_service.dart';
import '/shops/shops_strip.dart';
import '/theme/ekb_breakpoints.dart';
import '/theme/ekb_typography.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import 'package:smooth_page_indicator/smooth_page_indicator.dart'
    as smooth_page_indicator;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'category_block_background.dart';
import 'dbdd_model.dart';
export 'dbdd_model.dart';

/// Layered elevation tokens for the home screen.
const _shadowBanner = [
  BoxShadow(
    color: Color(0x06000000),
    blurRadius: 14,
    offset: Offset(0, 4),
    spreadRadius: -5,
  ),
];

class _DbddCategory {
  const _DbddCategory(
    this.assetPath,
    this.labelKey,
    this.catId, {
    this.iconOffset = Offset.zero,
    this.iconSize = 56,
    this.iconRotationDeg = -8,
  });
  final String assetPath;
  final String labelKey;
  final int catId;
  final Offset iconOffset;
  final double iconSize;
  final double iconRotationDeg;
}

class DbddWidget extends StatefulWidget {
  const DbddWidget({super.key});

  static String routeName = 'dbdd';
  static String routePath = '/dbdd';

  /// Повторное нажатие на вкладку «Главная»: лента прокручивается наверх,
  /// а если уже наверху — обновляется (как в Авито / Instagram).
  static final ValueNotifier<int> reselect = ValueNotifier<int>(0);

  @override
  State<DbddWidget> createState() => _DbddWidgetState();
}

class _DbddWidgetState extends State<DbddWidget> {
  late DbddModel _model;

  final scaffoldKey = GlobalKey<ScaffoldState>();
  final ScrollController _feedScroll = ScrollController();
  final GlobalKey<RefreshIndicatorState> _refreshKey =
      GlobalKey<RefreshIndicatorState>();
  Timer? _carouselTimer;
  int? _carouselSlideCount;
  late Future<List<CaruselRow>> _carouselFuture;

  /// Магазины и услуги вместо баннеров (если включено и есть в базе).
  Future<(List<EkbShop>, List<String>)>? _shopsFuture;

  Future<(List<EkbShop>, List<String>)> _loadShops() async {
    final shops = await ShopsService.loadShopsForHome();
    return (shops, await ShopsService.recentShopIds());
  }

  /// Баннеры не загрузились за все попытки — вернём их при обновлении ленты.
  bool _carouselFailed = false;
  // Живут, пока живо приложение: главная пересоздаётся при каждой смене
  // вкладки, и без этого счётчики и баннер мигали и грузились заново.
  static Map<int, int> _lastCategoryCounts = const {};
  static List<CaruselRow>? _lastCarousel;
  Map<int, int> _categoryCounts = _lastCategoryCounts;

  static const _bg = Colors.white;
  static const _blue = EkbTypography.brandBlue;
  static const _text3 = EkbTypography.textMuted;
  static const _pageHPad = 20.0;

  static const _categories = [
    _DbddCategory(
      'assets/images/categories/category_apartment.png',
      'cukp48gd',
      3,
      iconOffset: Offset(0, 10),
      iconRotationDeg: 0,
      iconSize: 62,
    ),
    _DbddCategory(
      'assets/images/categories/category_job.png',
      'me5sh2dc',
      2,
      iconRotationDeg: 3,
      iconSize: 62,
    ),
    _DbddCategory(
      'assets/images/categories/category_border.png',
      '4lwpgqmm',
      14,
      iconRotationDeg: 2,
      iconSize: 64,
    ),
    _DbddCategory(
      'assets/images/categories/category_auto.png',
      'r4qsbrdp',
      1,
      iconOffset: Offset(-2, 0),
      iconRotationDeg: -3,
      iconSize: 66,
    ),
    _DbddCategory(
      'assets/images/categories/category_entertainment.png',
      'vp95t6yz',
      13,
      iconRotationDeg: -6,
      iconSize: 60,
    ),
    _DbddCategory(
      'assets/images/categories/category_services.png',
      'ccc9cors',
      4,
      iconRotationDeg: -5,
      iconSize: 62,
    ),
    _DbddCategory(
      'assets/images/categories/category_sale_v2.png',
      'pnpqtuk7',
      9,
      iconRotationDeg: 2,
      iconSize: 60,
    ),
    _DbddCategory(
      'assets/images/categories/category_parttime.png',
      'noun7do1',
      5,
      iconRotationDeg: -2,
      iconSize: 60,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => DbddModel());
    DbddWidget.reselect.addListener(_onReselect);
    if (kShopsEnabled) _shopsFuture = _loadShops();
    final cachedSlides = _lastCarousel;
    _carouselFuture =
        cachedSlides != null ? Future.value(cachedSlides) : _loadCarousel();
    // Counts are a nice-to-have: let the feed's first page go first.
    _model.firstNetworkPage.future
        .timeout(const Duration(seconds: 6), onTimeout: () {})
        .then((_) {
      if (mounted) _loadCategoryCounts();
    });
  }

  /// Баннеры с повтором: первый запрос на старте может упасть (сеть ещё
  /// не поднялась), а FutureBuilder сам не перезапрашивает.
  Future<List<CaruselRow>> _loadCarousel() async {
    const attempts = 3;
    for (var i = 1; i <= attempts; i++) {
      try {
        final rows = await CaruselTable().queryRows(queryFn: (q) => q);
        debugPrint('carousel loaded: ${rows.length} slides');
        _lastCarousel = rows;
        return rows;
      } catch (e) {
        debugPrint('carousel load failed (attempt $i/$attempts): $e');
        if (i == attempts) {
          _carouselFailed = true;
          rethrow;
        }
        await Future.delayed(Duration(seconds: 2 * i));
      }
    }
    return const [];
  }

  /// Считает объявления для плиток главного экрана — с подкатегориями,
  /// как лента категории (см. buildCategoryIdFilter).
  Future<void> _loadCategoryCounts() async {
    final rootIds = _categories.map((c) => c.catId).toList();

    // One request for all tiles (supabase/category_root_counts.sql).
    try {
      final rows = await SupaFlow.client.rpc(
        'category_root_counts',
        params: {'root_ids': rootIds},
      );
      if (rows is List) {
        final counts = <int, int>{
          for (final row in rows)
            if (row is Map && row['root_id'] != null && row['cnt'] != null)
              (row['root_id'] as num).toInt(): (row['cnt'] as num).toInt(),
        };
        if (!mounted) return;
        setState(() => _categoryCounts = _lastCategoryCounts = counts);
        return;
      }
    } catch (e) {
      // Function not created yet — fall back to one count per tile.
      debugPrint('category_root_counts unavailable: $e');
    }

    try {
      final subs = await CategoriesTable().queryRows(
        queryFn: (q) => q.inFilter('parent_id1', rootIds),
      );
      final childIds = <int, List<int>>{};
      for (final sub in subs) {
        final parent = sub.parentId1;
        if (parent != null) {
          (childIds[parent] ??= []).add(sub.id1);
        }
      }

      final entries = await Future.wait(rootIds.map((rootId) async {
        try {
          final res = await SupaFlow.client
              .from('listings')
              .select('id')
              .filter(
                'category_id',
                'in',
                '(${{rootId, ...?childIds[rootId]}.join(',')})',
              )
              .limit(1)
              .count(CountOption.exact);
          return MapEntry(rootId, res.count);
        } catch (e) {
          debugPrint('category count $rootId failed: $e');
          return null;
        }
      }));

      if (!mounted) return;
      final counts = {
        for (final e in entries)
          if (e != null) e.key: e.value,
      };
      setState(() => _categoryCounts = _lastCategoryCounts = counts);
    } catch (e) {
      // Без счётчиков плитки просто остаются без цифр.
      debugPrint('category counts failed: $e');
    }
  }

  static String _formatCount(int count) => count > 99 ? '99+' : '$count';

  @override
  void dispose() {
    DbddWidget.reselect.removeListener(_onReselect);
    _feedScroll.dispose();
    _carouselTimer?.cancel();
    _model.dispose();
    super.dispose();
  }

  void _onReselect() {
    if (!mounted) return;
    // Главных может быть несколько (под другими экранами, на скрытых
    // вкладках) — реагирует только та, что сейчас видна.
    if (!TickerMode.getValuesNotifier(context).value.enabled ||
        !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return;
    }
    if (_feedScroll.hasClients && _feedScroll.offset > 0) {
      _feedScroll.animateTo(
        0,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    } else {
      // Уже наверху — обновляем ленту с тем же индикатором, что и
      // «потянуть вниз».
      _refreshKey.currentState?.show();
    }
  }

  /// Категории для окна «Ещё»: грузим один раз, а не при каждой
  /// перестройке окна. При ошибке — новая попытка при следующем открытии.
  Future<List<CategoriesRow>>? _rootCategoriesFuture;

  Future<List<CategoriesRow>> _fetchCategories() async {
    try {
      return await CategoriesTable()
          .queryRows(queryFn: (q) => q.order('id1', ascending: true))
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      _rootCategoriesFuture = null;
      rethrow;
    }
  }

  void _ensureCarouselAutoScroll(int slideCount) {
    if (_carouselSlideCount == slideCount && _carouselTimer != null) {
      return;
    }
    _carouselSlideCount = slideCount;
    _carouselTimer?.cancel();
    _carouselTimer = null;
    if (slideCount <= 1) {
      return;
    }
    _carouselTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) {
        return;
      }
      // Главную закрыла другая страница или приложение свёрнуто — не листаем,
      // чтобы не тратить батарею.
      // Главная скрыта на другой вкладке (IndexedStack) — тоже не листаем.
      if (WidgetsBinding.instance.lifecycleState !=
              AppLifecycleState.resumed ||
          !(ModalRoute.of(context)?.isCurrent ?? true) ||
          // Без подписки: иначе каждое переключение вкладки перестраивало
          // бы всю главную.
          !TickerMode.getValuesNotifier(context).value.enabled) {
        return;
      }
      final controller = _model.pageViewController;
      if (controller == null || !controller.hasClients) {
        return;
      }
      final current = controller.page?.round() ?? 0;
      final next = (current + 1) % slideCount;
      controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  Widget _header(BuildContext context) {
    final lang = FFLocalizations.of(context).languageCode;
    final topPad = MediaQuery.paddingOf(context).top;

    return EkbAppBarBackground(
      padding: EdgeInsets.fromLTRB(20, topPad + 14, 20, 12),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: EkbBreakpoints.maxHeaderWidth),
          child: SizedBox(
            height: 46,
            child: Row(
              children: [
                _langSwitch(context, lang),
                const SizedBox(width: 12),
                Expanded(child: _searchBar(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _langSwitch(BuildContext context, String lang) {
    Widget langBtn(String code, String label, VoidCallback onTap) {
      final active = lang == code;
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: EkbTypography.inter(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              color: active ? _blue : Colors.white.withValues(alpha: 0.88),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 46,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          langBtn(
            'ky',
            FFLocalizations.of(context).getText('l8qpitx7' /* KG */),
            () => setAppLanguage(context, 'ky'),
          ),
          langBtn(
            'ru',
            FFLocalizations.of(context).getText('qai395nv' /* RU */),
            () => setAppLanguage(context, 'ru'),
          ),
        ],
      ),
    );
  }

  Widget _searchBar(BuildContext context) {
    return InkWell(
      onTap: () => context.pushNamed(Searchpage22Widget.routeName),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(999),
          boxShadow: _shadowBanner,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.search_rounded, color: _text3, size: 18),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                FFLocalizations.of(context).getText('fmw9cm8g' /* Найти */),
                textAlign: TextAlign.center,
                style: EkbTypography.searchHint,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            // Invisible spacer mirroring the icon + gap width, so the text
            // above stays perfectly centered while the icon "follows" it.
            const SizedBox(width: 26),
          ],
        ),
      ),
    );
  }

  void _openCategoryById(BuildContext context, int catId) {
    context.pushNamed(
      TovarypocategoyWidget.routeName,
      queryParameters: {
        'paramcatid': serializeParam(catId, ParamType.int),
      }.withoutNulls,
    );
  }

  /// PNG-иконки для всех корневых категорий в bottom sheet.
  static const _sheetCategoryAssets = <int, String>{
    1: 'assets/images/categories/category_auto.png',
    2: 'assets/images/categories/category_job.png',
    3: 'assets/images/categories/category_apartment.png',
    4: 'assets/images/categories/category_services.png',
    5: 'assets/images/categories/category_parttime.png',
    6: 'assets/images/categories/category_repair.png',
    7: 'assets/images/categories/category_beauty.png',
    8: 'assets/images/categories/category_kids.png',
    9: 'assets/images/categories/category_sale_v2.png',
    11: 'assets/images/categories/category_from_kg.png',
    12: 'assets/images/categories/category_hotel.png',
    13: 'assets/images/categories/category_entertainment.png',
    14: 'assets/images/categories/category_border.png',
  };

  Widget _sheetCategoryLeading(int id1) {
    final asset =
        _sheetCategoryAssets[id1] ?? 'assets/images/categories/category_sale_v2.png';
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F7),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Image.asset(
          asset,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
        ),
      ),
    );
  }

  Future<void> _openCategoriesSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.72;
        return SafeArea(
          child: SizedBox(
            height: maxHeight,
            child: Column(
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D5DB),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                  child: Row(
                    children: [
                      const SizedBox(width: 40),
                      Expanded(
                        child: Text(
                          FFLocalizations.of(context).getText('zvs9dp80'),
                          textAlign: TextAlign.center,
                          style: EkbTypography.inter(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: EkbTypography.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: EkbTypography.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE5E7EB)),
                Expanded(
                  child: FutureBuilder<List<CategoriesRow>>(
                    future: _rootCategoriesFuture ??= _fetchCategories(),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              FFLocalizations.of(context).getVariableText(
                                ruText:
                                    'Не удалось загрузить. Проверьте интернет',
                                kyText:
                                    'Жүктөлгөн жок. Интернетти текшерип, кайра аракет кылыңыз',
                              ),
                              textAlign: TextAlign.center,
                              style: EkbTypography.listingDesc,
                            ),
                          ),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          ),
                        );
                      }
                      final roots =
                          snapshot.data!.where((c) => c.isRoot).toList();
                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
                        itemCount: roots.length,
                        separatorBuilder: (_, __) => const Divider(
                          height: 1,
                          indent: 72,
                          color: Color(0xFFF3F4F6),
                        ),
                        itemBuilder: (itemContext, index) {
                          final cat = roots[index];
                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () {
                                Navigator.pop(sheetContext);
                                _openCategoryById(context, cat.id1);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    _sheetCategoryLeading(cat.id1),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Text(
                                        cat.name,
                                        style: EkbTypography.inter(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w500,
                                          color: EkbTypography.textPrimary,
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: EkbTypography.textMuted,
                                      size: 22,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _categoryTile(BuildContext context, _DbddCategory cat) {
    const tileBg = Color(0xFFF5F5F7);
    const tileRadius = 12.0;
    const iconSize = 77.0;
    final radius = BorderRadius.circular(tileRadius);
    final count = _categoryCounts[cat.catId];
    final tile = ClipRRect(
      borderRadius: radius,
      child: Material(
        color: tileBg,
        borderRadius: radius,
        child: InkWell(
          onTap: () => _openCategoryById(context, cat.catId),
          borderRadius: radius,
          splashColor: Colors.black.withValues(alpha: 0.06),
          highlightColor: const Color(0xFFEDEBE9),
          child: SizedBox(
            height: 92,
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned(
                  right: -10,
                  bottom: -12,
                  width: iconSize,
                  height: iconSize,
                  child: IgnorePointer(
                    child: Transform.rotate(
                      angle: cat.iconRotationDeg * math.pi / 180,
                      child: Transform.translate(
                        offset: cat.iconOffset,
                        child: Image.asset(
                          cat.assetPath,
                          width: iconSize,
                          height: iconSize,
                          fit: BoxFit.contain,
                          alignment: Alignment.bottomRight,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 9,
                  top: 12,
                  right: 8,
                  child: Text(
                    FFLocalizations.of(context).getText(cat.labelKey),
                    textAlign: TextAlign.left,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: EkbTypography.category,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (count == null || count <= 0) return tile;

    // Обрезаем по скруглению плитки, чтобы бейдж в углу не торчал.
    return ClipRRect(
      borderRadius: radius,
      child: Stack(
        children: [
          Positioned.fill(child: tile),
          Positioned(
            left: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.white,
                  // Как у плитки (12): скругление справа сверху и слева снизу.
                  borderRadius: const BorderRadius.only(
                    topRight: Radius.circular(tileRadius),
                    bottomLeft: Radius.circular(tileRadius),
                  ),
                ),
                child: Text(
                  _formatCount(count),
                  style: EkbTypography.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                      color: const Color(0xFF0B3A6E),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _moreCategoryTile(BuildContext context) {
    // Translucent like KG/RU + white highlights for 3D (no blue glow).
    const radius = 12.0;
    final r = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _openCategoriesSheet(context),
            borderRadius: r,
            splashColor: Colors.black.withValues(alpha: 0.06),
            highlightColor: Colors.black.withValues(alpha: 0.04),
            child: Ink(
              height: 92,
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: r,
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 1.05,
                  colors: [
                    Colors.white.withValues(alpha: 0.42),
                    Colors.white.withValues(alpha: 0.28),
                    const Color(0xFFF5F5F7).withValues(alpha: 0.55),
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
                border: Border.all(
                  color: Colors.black.withValues(alpha: 0.08),
                  width: 0.7,
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: 26,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(radius),
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white.withValues(alpha: 0.55),
                              Colors.white.withValues(alpha: 0.18),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: -8,
                    top: -10,
                    width: 52,
                    height: 52,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.5),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 28,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(radius),
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.06),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 1,
                    right: 1,
                    top: 0.6,
                    height: 1,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: LinearGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.0),
                              Colors.white.withValues(alpha: 0.7),
                              Colors.white.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: Text(
                      FFLocalizations.of(context).getText('dbddmore'),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: EkbTypography.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: EkbTypography.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoriesGrid(BuildContext context) {
    // 7 категорий + плитка «ещё» = 2 ряда по 4 (на узких) или 1 ряд по 8 (на широких экранах).
    const visibleCount = 7;
    final homeCount = math.min(_categories.length, visibleCount);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 900;
    final catCols = isWide ? 8 : 4;
    final maxCatWidth = isWide ? 1080.0 : 720.0;
    final totalItems = homeCount + 1;
    final rowCount = (totalItems / catCols).ceil();

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxCatWidth),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(_pageHPad, 14, _pageHPad, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int r = 0; r < rowCount; r++) ...[
                if (r > 0) const SizedBox(height: 8),
                Row(
                  children: [
                    for (int c = 0; c < catCols; c++) ...[
                      if (c > 0) const SizedBox(width: 8),
                      Expanded(
                        child: () {
                          final idx = r * catCols + c;
                          if (idx < homeCount) {
                            return SizedBox(
                              height: 92,
                              child: _categoryTile(context, _categories[idx]),
                            );
                          } else if (idx == homeCount) {
                            return SizedBox(
                              height: 92,
                              child: _moreCategoryTile(context),
                            );
                          }
                          return const SizedBox(height: 92);
                        }(),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _bannerShimmer() {
    return const ShimmerBox(
      width: double.infinity,
      height: double.infinity,
      borderRadius: BorderRadius.all(Radius.circular(10)),
    );
  }

  Widget _bannerSkeleton([double height = 136]) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        boxShadow: _shadowBanner,
      ),
      clipBehavior: Clip.antiAlias,
      child: _bannerShimmer(),
    );
  }

  /// Над категориями: лента магазинов и услуг (когда включена и в базе
  /// есть магазины), иначе — баннеры, как раньше.
  Widget _topBlock(BuildContext context) {
    Widget banners() => Padding(
          padding: const EdgeInsets.fromLTRB(_pageHPad, 10, _pageHPad, 0),
          child: _bannerCarousel(context),
        );
    final shopsFuture = _shopsFuture;
    if (shopsFuture == null) return banners();
    return FutureBuilder<(List<EkbShop>, List<String>)>(
      future: shopsFuture,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null) {
          // Пока грузится — место ленты, чтобы главная не прыгала.
          return snapshot.connectionState == ConnectionState.done
              ? banners()
              : const SizedBox(height: 140);
        }
        final (shops, recent) = data;
        if (shops.isEmpty) return banners();
        return Padding(
          padding: const EdgeInsets.only(top: 14),
          child: ShopsStrip(
            shops: shops,
            recentIds: recent,
            horizontalPadding: _pageHPad,
          ),
        );
      },
    );
  }

  Widget _bannerCarousel(BuildContext context) {
    final isTablet = EkbBreakpoints.isTablet(context);
    final bannerHeight = isTablet ? 168.0 : 136.0;
    final maxBannerWidth = isTablet ? 960.0 : 720.0;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxBannerWidth),
        child: FutureBuilder<List<CaruselRow>>(
          future: _carouselFuture,
          initialData: _lastCarousel,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              // Все попытки упали — не держим вечный скелетон.
              return const SizedBox.shrink();
            }
            if (!snapshot.hasData) {
              return _bannerSkeleton(bannerHeight);
            }
            final slides = snapshot.data!;
            if (slides.isEmpty) {
              return const SizedBox.shrink();
            }

            _model.pageViewController ??= PageController();

            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                _ensureCarouselAutoScroll(slides.length);
              }
            });

            return Container(
              height: bannerHeight,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                boxShadow: _shadowBanner,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
              PageView.builder(
                controller: _model.pageViewController,
                // Индикатор сам слушает контроллер — перестраивать всю
                // главную каждые 3 секунды не нужно.
                itemCount: slides.length,
                itemBuilder: (context, index) {
                  final slide = slides[index];
                  return InkWell(
                    onTap: () async {
                      if (slide.links != null &&
                          slide.links!.trim().isNotEmpty) {
                        await launchURL(slide.links!);
                      }
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CachedNetworkImage(
                          imageUrl: valueOrDefault<String>(
                            slide.images,
                            'https://images.unsplash.com/photo-1555215695-3004980ad54e',
                          ),
                          cacheManager: EkbImageCacheManager.instance,
                          fit: BoxFit.cover,
                          fadeInDuration: const Duration(milliseconds: 250),
                          placeholder: (_, __) => _bannerShimmer(),
                          errorWidget: (_, url, error) {
                            debugPrint('carousel image failed: $url $error');
                            return Container(
                              color: const Color(0xFF0F172A),
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
              Positioned(
                bottom: 12,
                right: 16,
                child: smooth_page_indicator.SmoothPageIndicator(
                  controller: _model.pageViewController!,
                  count: slides.length,
                  axisDirection: Axis.horizontal,
                  onDotClicked: (i) async {
                    await _model.pageViewController!.animateToPage(
                      i,
                      duration: const Duration(milliseconds: 450),
                      curve: Curves.easeInOut,
                    );
                  },
                  effect: const smooth_page_indicator.ExpandingDotsEffect(
                    expansionFactor: 3.3,
                    spacing: 5,
                    radius: 3,
                    dotWidth: 6,
                    dotHeight: 6,
                    dotColor: Colors.white,
                    activeDotColor: _blue,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  ),
);
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final hPad = screenWidth > EkbBreakpoints.maxContentWidth
        ? (screenWidth - EkbBreakpoints.maxContentWidth) / 2 + 8
        : 8.0;

    return GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
        FocusManager.instance.primaryFocus?.unfocus();
      },
      // Свой контроллер ленты отдаём как «основной»: тап по статус-бару на
      // iPhone снова прокручивает главную наверх.
      child: PrimaryScrollController(
        controller: _feedScroll,
        child: Scaffold(
        key: scaffoldKey,
        backgroundColor: _bg,
        body: SafeArea(
          top: false,
          left: false,
          right: false,
          child: Column(
            children: [
              _header(context),
              Expanded(
                child: RefreshIndicator(
                  key: _refreshKey,
                  color: _blue,
                  onRefresh: () async {
                    final ok = await _model.refreshFeed();
                    if (!mounted) return;
                    if (ok) {
                      unawaited(_loadCategoryCounts());
                      InterestStrip.reload.value++;
                      // Магазины тоже обновляем (старые остаются на экране,
                      // пока грузятся новые).
                      if (kShopsEnabled) {
                        setState(() => _shopsFuture = _loadShops());
                      }
                      if (_carouselFailed) {
                        setState(() {
                          _carouselFailed = false;
                          _carouselFuture = _loadCarousel();
                        });
                      }
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          content: Text(
                            FFLocalizations.of(context).getVariableText(
                              ruText: 'Нет связи. Показаны сохранённые объявления',
                              kyText: 'Байланыш жок. Сакталган жарыялар көрсөтүлдү',
                            ),
                          ),
                        ),
                      );
                    }
                  },
                  child: CustomScrollView(
                  controller: _feedScroll,
                  // Тянется вниз даже когда лента короткая — для обновления.
                  physics: const AlwaysScrollableScrollPhysics(),
                  scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                  slivers: [
                    SliverToBoxAdapter(child: _topBlock(context)),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: _categoriesGrid(context),
                      ),
                    ),
                    // «Сизге»: по интересам с этого телефона; нет — блока нет.
                    const SliverToBoxAdapter(
                      child: InterestStrip(horizontalPadding: _pageHPad),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 0),
                      sliver: PagedSliverGrid<ApiPagingParams, dynamic>(
                        shrinkWrapFirstPageIndicators: true,
                        pagingController: _model.setGridViewController2(
                          (nextPageMarker) => GlavniapiCall.call(
                            offsetl: valueOrDefault<int>(
                              nextPageMarker.numItems,
                              0,
                            ),
                          ),
                        ),
                        gridDelegate: EkbBreakpoints.listingGridDelegate(
                            mainAxisExtent: EkbListingCard.gridExtent(context)),
                        builderDelegate: PagedChildBuilderDelegate<dynamic>(
                          firstPageProgressIndicatorBuilder: (_) =>
                              const _ListingSkeletonGrid(),
                          firstPageErrorIndicatorBuilder: (_) => _FeedError(
                            message: FFLocalizations.of(context)
                                .getText('dbdderr1'),
                            onRetry: () => _model.gridViewPagingController2
                                ?.retryLastFailedRequest(),
                          ),
                          newPageErrorIndicatorBuilder: (_) => _FeedError(
                            compact: true,
                            onRetry: () => _model.gridViewPagingController2
                                ?.retryLastFailedRequest(),
                          ),
                          newPageProgressIndicatorBuilder: (_) => const Padding(
                            padding: EdgeInsets.fromLTRB(20, 12, 20, 8),
                            child: RunningLoaderBar(),
                          ),
                          noItemsFoundIndicatorBuilder: (_) => Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              FFLocalizations.of(context).getText('dbddemp1'),
                              textAlign: TextAlign.center,
                              style: EkbTypography.listingDesc,
                            ),
                          ),
                          itemBuilder: (context, item, index) =>
                              EkbListingCard.fromJson(item, hero: true),
                        ),
                      ),
                    ),
                    const SliverToBoxAdapter(
                      child: SizedBox(height: 72),
                    ),
                  ],
                ),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _ListingSkeletonGrid extends StatelessWidget {
  const _ListingSkeletonGrid();

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final cols = EkbBreakpoints.gridColumnsForWidth(screenWidth);
    const rowCount = 3;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int r = 0; r < rowCount; r++) ...[
          if (r > 0) const SizedBox(height: 12.0),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (int c = 0; c < cols; c++) ...[
                if (c > 0) const SizedBox(width: 12.0),
                const Expanded(child: EkbListingCardSkeleton()),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

/// Ошибка загрузки ленты с кнопкой «Повторить» (раньше был только текст).
class _FeedError extends StatelessWidget {
  const _FeedError({
    required this.onRetry,
    this.message,
    this.compact = false,
  });

  final VoidCallback onRetry;
  final String? message;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final retry = FFLocalizations.of(context).getVariableText(
      ruText: 'Повторить',
      kyText: 'Кайталоо',
    );
    final button = FilledButton(
      onPressed: onRetry,
      style: FilledButton.styleFrom(
        backgroundColor: EkbTypography.brandBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
      ),
      child: Text(
        retry,
        style: EkbTypography.inter(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    );
    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(child: button),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message != null)
            Text(
              message!,
              textAlign: TextAlign.center,
              style: EkbTypography.listingDesc,
            ),
          const SizedBox(height: 14),
          button,
        ],
      ),
    );
  }
}
