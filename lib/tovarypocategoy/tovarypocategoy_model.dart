import '/backend/api_requests/api_calls.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/services/moderation_service.dart';
import 'tovarypocategoy_widget.dart' show TovarypocategoyWidget;
import 'package:flutter/material.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

class TovarypocategoyModel extends FlutterFlowModel<TovarypocategoyWidget> {
  ///  State fields for stateful widgets in this page.

  // State field(s) for GridView widget.

  PagingController<ApiPagingParams, dynamic>? gridViewPagingController;
  Function(ApiPagingParams nextPageMarker)? gridViewApiCall;

  @override
  void initState(BuildContext context) {
    // Заблокированные продавцы: убираем их объявления из ленты категории.
    ModerationService.revision.addListener(_applyBlockFilter);
    ModerationService.getBlockedUserIds();
  }

  void _applyBlockFilter() {
    final controller = gridViewPagingController;
    final items = controller?.itemList;
    if (controller == null || items == null) return;
    final visible = ModerationService.withoutBlocked(items);
    if (visible.length == items.length) return;
    // Скрыли всё, что было на экране, — перезапрашиваем ленту, иначе она
    // осталась бы пустой навсегда.
    if (visible.isEmpty && controller.nextPageKey != null) {
      refreshGrid();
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
    gridViewPagingController?.dispose();
  }

  /// Сброс пагинации при смене чипа подкатегории.
  void resetGridController() {
    gridViewPagingController?.dispose();
    gridViewPagingController = null;
    gridViewApiCall = null;
  }

  /// Additional helper methods.
  PagingController<ApiPagingParams, dynamic> setGridViewController(
    Function(ApiPagingParams) apiCall,
  ) {
    gridViewApiCall = apiCall;
    return gridViewPagingController ??= _createGridViewController(apiCall);
  }

  PagingController<ApiPagingParams, dynamic> _createGridViewController(
    Function(ApiPagingParams) query,
  ) {
    final controller = PagingController<ApiPagingParams, dynamic>(
      firstPageKey: ApiPagingParams(
        nextPageNumber: 0,
        numItems: 0,
        lastResponse: null,
      ),
    );
    return controller..addPageRequestListener(gridViewApibirPage);
  }

  /// Растёт при каждой смене подкатегории: ответы на старые запросы
  /// отбрасываются и не подмешиваются в новую ленту.
  int _requestGeneration = 0;

  /// Смена чипа подкатегории: перезапрашиваем ленту с первой страницы.
  void refreshGrid() {
    _requestGeneration++;
    final controller = gridViewPagingController;
    if (controller == null) return;
    // См. Поиск: иначе при смене чипа во время первой загрузки лента
    // зависала на скелетоне навсегда.
    if (controller.value.status == PagingStatus.loadingFirstPage) {
      controller.error = 'reload';
    }
    controller.refresh();
  }

  void gridViewApibirPage(ApiPagingParams nextPageMarker) {
    final generation = _requestGeneration;
    (gridViewApiCall!(nextPageMarker) as Future<dynamic>)
        .timeout(const Duration(seconds: 8))
        .then((gridViewApibirResponse) {
      if (generation != _requestGeneration) return;
      // ApiManager при обрыве сети не бросает ошибку, а возвращает код -1 —
      // без этой проверки лента показала бы «объявлений нет» вместо ошибки.
      if (gridViewApibirResponse is! ApiCallResponse ||
          !gridViewApibirResponse.succeeded) {
        throw Exception('category feed request failed');
      }
      final pageItems = (getJsonField(
                gridViewApibirResponse.jsonBody,
                r'''$''',
              ) ??
              [])
          .toList() as List;
      final newNumItems = nextPageMarker.numItems + pageItems.length;
      // Заблокированных скрываем; следующий offset — по всей странице.
      final visible = ModerationService.withoutBlocked(pageItems);
      final nextKey = (pageItems.length >= glavniapiPageSize)
          ? ApiPagingParams(
              nextPageNumber: nextPageMarker.nextPageNumber + 1,
              numItems: newNumItems,
              lastResponse: gridViewApibirResponse,
            )
          : null;
      // Вся страница от заблокированного продавца (спамер забил категорию) —
      // сразу берём следующую, иначе лента показала бы «объявлений нет».
      if (visible.isEmpty && nextKey != null) {
        gridViewApibirPage(nextKey);
        return;
      }
      gridViewPagingController?.appendPage(visible, nextKey);
    }).catchError((Object error) {
      if (generation != _requestGeneration) return;
      gridViewPagingController?.error = error;
    });
  }
}
