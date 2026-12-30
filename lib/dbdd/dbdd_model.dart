import 'dart:async';

import '/backend/api_requests/api_calls.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/services/feed_cache.dart';
import '/services/moderation_service.dart';
import 'dbdd_widget.dart' show DbddWidget;
import 'package:flutter/material.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

class DbddModel extends FlutterFlowModel<DbddWidget> {
  ///  State fields for stateful widgets in this page.

  // State field(s) for PageView widget.
  PageController? pageViewController;

  int get pageViewCurrentIndex => pageViewController != null &&
          pageViewController!.hasClients &&
          pageViewController!.page != null
      ? pageViewController!.page!.round()
      : 0;
  // State field(s) for GridView widget.

  PagingController<ApiPagingParams, dynamic>? gridViewPagingController2;
  Function(ApiPagingParams nextPageMarker)? gridViewApiCall2;

  @override
  void initState(BuildContext context) {
    // Заблокированные продавцы: подгружаем список и убираем их объявления
    // из ленты, как только он изменится (в т.ч. сразу после «Заблокировать»).
    ModerationService.revision.addListener(_applyBlockFilter);
    unawaited(ModerationService.getBlockedUserIds());
  }

  /// Перезапуск ленты с первой страницы (её пропустит рекурсия, если она
  /// вся от заблокированных). Старые ответы отбрасываются; во время первой
  /// загрузки refresh() сам по себе ничего не менял бы — см. Поиск, круг 5.
  void _restartFeed() {
    final controller = gridViewPagingController2;
    if (controller == null) return;
    _feedGeneration++;
    if (controller.value.status == PagingStatus.loadingFirstPage) {
      controller.error = 'reload';
    }
    controller.refresh();
  }

  void _applyBlockFilter() {
    final controller = gridViewPagingController2;
    final items = controller?.itemList;
    if (controller == null || items == null) return;
    final visible = ModerationService.withoutBlocked(items);
    if (visible.length == items.length) return;
    if (visible.isEmpty && controller.nextPageKey != null) {
      _restartFeed();
      return;
    }
    controller.value = PagingState<ApiPagingParams, dynamic>(
      itemList: visible,
      nextPageKey: controller.nextPageKey,
      error: controller.error,
    );
  }

  @override
  void dispose() {
    ModerationService.revision.removeListener(_applyBlockFilter);
    // Главная пересоздаётся при каждом переключении вкладок — без этого
    // контроллеры баннера копились в памяти.
    pageViewController?.dispose();
    gridViewPagingController2?.dispose();
  }

  /// Additional helper methods.
  PagingController<ApiPagingParams, dynamic> setGridViewController2(
    Function(ApiPagingParams) apiCall,
  ) {
    gridViewApiCall2 = apiCall;
    return gridViewPagingController2 ??= _createGridViewController2(apiCall);
  }

  /// Start loading the next page while ~1.5 screens of cards are still
  /// below (2 columns × ~4 rows), instead of when the user hits the end.
  static const _prefetchItems = 8;

  /// Completes once the first page has come from the network (or failed),
  /// so lower-priority requests such as category counts can wait for it.
  final Completer<void> firstNetworkPage = Completer<void>();


  /// id объявлений, показанных из кэша. Считаем по id, а не по количеству:
  /// часть кэша могла быть скрыта (заблокированные продавцы), и тогда
  /// подсчёт по длине выбрасывал объявления второй страницы.
  Set<Object?> _seededIds = const {};

  void _markFirstNetworkPage() {
    if (!firstNetworkPage.isCompleted) firstNetworkPage.complete();
  }

  static Object? _idOf(dynamic item) => item is Map ? item['id'] : item;

  /// Дольше не ждём ленту: показываем «Повторить».
  static const _feedTimeout = Duration(seconds: 8);

  /// ApiManager не бросает ошибку при обрыве сети, а возвращает ответ
  /// с кодом -1 и пустым телом — без этой проверки лента показала бы
  /// «объявлений нет» вместо «Повторить».
  static Future<ApiCallResponse> _fetch(
    Function(ApiPagingParams) query,
    ApiPagingParams marker,
  ) async {
    final response =
        await (query(marker) as Future<dynamic>).timeout(_feedTimeout);
    if (response is! ApiCallResponse || !response.succeeded) {
      throw Exception('feed request failed: '
          '${response is ApiCallResponse ? response.statusCode : response}');
    }
    return response;
  }

  static List<dynamic> _itemsOf(dynamic response) =>
      (getJsonField(response.jsonBody, r'''$''') ?? []).toList() as List;

  PagingController<ApiPagingParams, dynamic> _createGridViewController2(
    Function(ApiPagingParams) query,
  ) {
    final firstKey = ApiPagingParams(
      nextPageNumber: 0,
      numItems: 0,
      lastResponse: null,
    );
    final cached = FeedCache.items;

    // No saved feed (first launch) — behave as before: skeleton, then page 0.
    // Так же, если весь кэш — от заблокированных: иначе пустой список с
    // «есть ещё» показал бы «объявлений нет» и не стал бы грузить дальше.
    if (cached == null ||
        cached.isEmpty ||
        ModerationService.withoutBlocked(cached).isEmpty) {
      return PagingController<ApiPagingParams, dynamic>(
        firstPageKey: firstKey,
        invisibleItemsThreshold: _prefetchItems,
      )..addPageRequestListener(gridViewGlavniapiPage2);
    }

    // Saved feed — show it right away, refresh page 0 quietly.
    _seededIds = cached.map(_idOf).toSet();
    final controller = PagingController<ApiPagingParams, dynamic>.fromValue(
      PagingState<ApiPagingParams, dynamic>(
        itemList: ModerationService.withoutBlocked(List<dynamic>.from(cached)),
        nextPageKey: ApiPagingParams(
          nextPageNumber: 1,
          numItems: cached.length,
          lastResponse: null,
        ),
      ),
      firstPageKey: firstKey,
      invisibleItemsThreshold: _prefetchItems,
    )..addPageRequestListener(gridViewGlavniapiPage2);
    unawaited(_refreshFirstPage(query, firstKey));
    return controller;
  }

  Future<void> _refreshFirstPage(
    Function(ApiPagingParams) query,
    ApiPagingParams firstKey,
  ) async {
    final generation = _feedGeneration;
    try {
      final response = await _fetch(query, firstKey);
      // Пока ждали, ленту перезапустили — этот ответ уже не нужен.
      if (generation != _feedGeneration) return;
      final fresh = _itemsOf(response);
      final controller = gridViewPagingController2;
      if (controller == null) return;
      if (fresh.isEmpty) {
        unawaited(FeedCache.clear());
        _seededIds = const {};
        controller.value = const PagingState<ApiPagingParams, dynamic>(
          itemList: [],
          nextPageKey: null,
        );
        return;
      }
      unawaited(FeedCache.save(fresh));

      final current = controller.itemList ?? const [];
      final scrolledPast =
          current.any((item) => !_seededIds.contains(_idOf(item)));
      if (!scrolledPast) {
        if (ModerationService.withoutBlocked(fresh).isEmpty &&
            fresh.length >= glavniapiPageSize) {
          _restartFeed();
          return;
        }
        // Still only the saved page on screen — swap it for the fresh one.
        controller.value = PagingState<ApiPagingParams, dynamic>(
          itemList: ModerationService.withoutBlocked(fresh),
          nextPageKey: fresh.length < glavniapiPageSize
              ? null
              : ApiPagingParams(
                  nextPageNumber: 1,
                  numItems: fresh.length,
                  lastResponse: response,
                ),
        );
      } else {
        // The user already scrolled further — replace the saved part only.
        final freshIds = fresh.map(_idOf).toSet();
        controller.value = PagingState<ApiPagingParams, dynamic>(
          itemList: [
            ...ModerationService.withoutBlocked(fresh),
            ...current.where((item) =>
                !_seededIds.contains(_idOf(item)) &&
                !freshIds.contains(_idOf(item))),
          ],
          nextPageKey: controller.nextPageKey,
          error: controller.error,
        );
      }
    } catch (e) {
      debugPrint('feed refresh failed: $e');
    } finally {
      _markFirstNetworkPage();
    }
  }

  /// «Потянуть вниз»: загружаем первую страницу заново и заменяем ленту.
  /// Пока идёт запрос, на экране остаётся то, что было.
  /// Возвращает false, если обновить не удалось (нет сети / таймаут).
  Future<bool> refreshFeed() async {
    final query = gridViewApiCall2;
    final controller = gridViewPagingController2;
    if (query == null || controller == null) return false;
    try {
      final response = await _fetch(
        query,
        ApiPagingParams(nextPageNumber: 0, numItems: 0, lastResponse: null),
      );
      final fresh = _itemsOf(response);
      unawaited(FeedCache.save(fresh));
      _seededIds = const {};
      if (ModerationService.withoutBlocked(fresh).isEmpty &&
          fresh.length >= glavniapiPageSize) {
        _restartFeed();
        return true;
      }
      // Ответы на запросы старой ленты (ещё в пути) больше не дописываются.
      _feedGeneration++;
      controller.value = PagingState<ApiPagingParams, dynamic>(
        // Скрываем заблокированных, но offset считаем по всей странице.
        itemList: ModerationService.withoutBlocked(fresh),
        nextPageKey: fresh.length < glavniapiPageSize
            ? null
            : ApiPagingParams(
                nextPageNumber: 1,
                numItems: fresh.length,
                lastResponse: response,
              ),
      );
      return true;
    } catch (e) {
      debugPrint('feed pull-to-refresh failed: $e');
      return false;
    }
  }

  /// Растёт при «потянуть для обновления».
  int _feedGeneration = 0;

  void gridViewGlavniapiPage2(ApiPagingParams nextPageMarker) {
    final generation = _feedGeneration;
    _fetch(gridViewApiCall2!, nextPageMarker)
          .then((gridViewGlavniapiResponse) {
        if (generation != _feedGeneration) {
          // Ответ для старой ленты — не дописываем, но первая загрузка
          // всё равно считается завершённой.
          if (nextPageMarker.numItems == 0) _markFirstNetworkPage();
          return;
        }
        final pageItems = _itemsOf(gridViewGlavniapiResponse);
        final newNumItems = nextPageMarker.numItems + pageItems.length;
        if (nextPageMarker.numItems == 0) {
          unawaited(FeedCache.save(pageItems));
          _markFirstNetworkPage();
        }
        // New listings shift offsets, so a page can repeat earlier items.
        final shownIds =
            (gridViewPagingController2?.itemList ?? const []).map(_idOf).toSet();
        final newItems = pageItems
            .where((item) =>
                !shownIds.contains(_idOf(item)) &&
                !ModerationService.isFromBlockedSeller(item))
            .toList();
        final nextKey = (pageItems.length >= glavniapiPageSize)
            ? ApiPagingParams(
                nextPageNumber: nextPageMarker.nextPageNumber + 1,
                numItems: newNumItems,
                lastResponse: gridViewGlavniapiResponse,
              )
            : null;
        // Вся страница — повторы или заблокированные: берём следующую,
        // иначе подгрузка остановилась бы.
        if (newItems.isEmpty && nextKey != null) {
          gridViewGlavniapiPage2(nextKey);
          return;
        }
        gridViewPagingController2?.appendPage(newItems, nextKey);
      }).catchError((Object error) {
        if (nextPageMarker.numItems == 0) _markFirstNetworkPage();
        if (generation != _feedGeneration) return;
        gridViewPagingController2?.error = error;
      });
  }
}
