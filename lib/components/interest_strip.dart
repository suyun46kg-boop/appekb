import 'package:flutter/material.dart';

import '/backend/api_requests/api_calls.dart';
import '/backend/category_utils.dart';
import '/components/ekb_listing_card.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/services/interests_service.dart';
import '/services/moderation_service.dart';
import '/theme/ekb_typography.dart';

/// Подборка «Сизге / Для вас» на главной: свежие объявления из категорий,
/// которые человек чаще всего смотрел. Без сервера — интересы хранятся на
/// телефоне. Нет интересов или мало объявлений — блока нет.
class InterestStrip extends StatefulWidget {
  const InterestStrip({super.key, this.horizontalPadding = 20});

  final double horizontalPadding;

  /// Смена значения — перезагрузить подборку (например, «потянуть вниз»).
  static final ValueNotifier<int> reload = ValueNotifier<int>(0);

  /// При выходе из аккаунта: подборка прошлого человека не должна мелькнуть.
  static void forget() => _InterestStripState._last = const [];

  @override
  State<InterestStrip> createState() => _InterestStripState();
}

class _InterestStripState extends State<InterestStrip> {
  static const _maxItems = 12;
  static const _minItems = 3;

  /// Последняя подборка за этот запуск: главная не мигает при возврате.
  static List<dynamic> _last = const [];

  List<dynamic> _items = _last;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    InterestStrip.reload.addListener(_load);
    // Подкатегории загрузились (на холодном старте — позже нас) — подборка
    // заново: без них по авто/работе/квартирам почти ничего не находилось.
    CategoryParents.parents.addListener(_load);
    // Заблокировали продавца — сразу убираем его объявления из подборки.
    ModerationService.revision.addListener(_onBlockedChanged);
    CategoryParents.ensureLoaded();
    _load();
  }

  @override
  void dispose() {
    InterestStrip.reload.removeListener(_load);
    CategoryParents.parents.removeListener(_load);
    ModerationService.revision.removeListener(_onBlockedChanged);
    super.dispose();
  }

  void _onBlockedChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final generation = ++_generation;
    try {
      // Подкатегории из старых записей приводим к основной категории.
      final views = [
        for (final v in await InterestsService.recentViews())
          CategoryParents.rootOf(v) ?? v,
      ];
      final top = topInterests(views);
      if (top.isEmpty) {
        _set(generation, const []);
        return;
      }
      final parents = CategoryParents.parents.value;
      final responses = await Future.wait(top.map((root) {
        final children = [
          for (final e in parents.entries)
            if (e.value == root) e.key,
        ];
        return ApibirCall.call(
          offset: 0,
          categoryId:
              buildCategoryIdFilter(rootId: root, childIds: children),
        ).timeout(const Duration(seconds: 8));
      }));
      final seen = <String>{};
      final items = <dynamic>[];
      for (final r in responses) {
        if (!r.succeeded) continue;
        final list = (getJsonField(r.jsonBody, r'''$''') ?? []) as List;
        for (final item in ModerationService.withoutBlocked(list)) {
          final id = getJsonField(item, r'''$.id''')?.toString() ?? '';
          if (id.isNotEmpty && seen.add(id)) items.add(item);
        }
      }
      // Свежие сверху, из всех интересных категорий вместе.
      items.sort((a, b) => '${getJsonField(b, r'''$.created_at''') ?? ''}'
          .compareTo('${getJsonField(a, r'''$.created_at''') ?? ''}'));
      _set(generation, items.take(_maxItems).toList());
    } catch (e) {
      // Нет сети — оставляем то, что было.
      debugPrint('Interest strip load failed: $e');
    }
  }

  void _set(int generation, List<dynamic> items) {
    if (!mounted || generation != _generation) return;
    _last = items;
    // Блок впервые появляется, а человек уже листает ленту — не вставляем
    // его над ней (контент уехал бы из-под пальца). Покажется после
    // «потянуть вниз» или при следующем открытии главной.
    final position =
        Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    final appearing = _items.length < _minItems && items.length >= _minItems;
    if (appearing &&
        position != null &&
        position.hasPixels &&
        position.pixels > 0) {
      return;
    }
    setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    final items = ModerationService.withoutBlocked(_items);
    if (items.length < _minItems) return const SizedBox.shrink();
    final pad = widget.horizontalPadding;
    final cardHeight = EkbListingCard.gridExtent(context);
    return LayoutBuilder(builder: (context, constraints) {
      // Видно две карточки и край третьей — понятно, что листается.
      final cardWidth =
          ((constraints.maxWidth - pad * 2 - 10) / 2.2).clamp(140.0, 220.0);
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 6, pad, 10),
              child: Text(
                FFLocalizations.of(context).getVariableText(
                  ruText: 'Для вас',
                  kyText: 'Сизге',
                ),
                style: EkbTypography.inter(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: EkbTypography.textPrimary,
                ),
              ),
            ),
            // +16 и вертикальные отступы — чтобы тень карточек не
            // обрезалась (у ListView обрезка по краю).
            SizedBox(
              height: cardHeight + 16,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.fromLTRB(pad, 4, pad, 12),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                // hero: false — та же карточка может быть и в ленте ниже,
                // а одинаковые Hero-теги на экране недопустимы.
                itemBuilder: (_, i) => SizedBox(
                  width: cardWidth,
                  child: EkbListingCard.fromJson(items[i]),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}
