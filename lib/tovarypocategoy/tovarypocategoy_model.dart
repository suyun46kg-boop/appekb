import '/backend/api_requests/api_calls.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import 'tovarypocategoy_widget.dart' show TovarypocategoyWidget;
import 'package:flutter/material.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

class TovarypocategoyModel extends FlutterFlowModel<TovarypocategoyWidget> {
  ///  State fields for stateful widgets in this page.

  // State field(s) for GridView widget.

  PagingController<ApiPagingParams, dynamic>? gridViewPagingController;
  Function(ApiPagingParams nextPageMarker)? gridViewApiCall;

  @override
  void initState(BuildContext context) {}

  @override
  void dispose() {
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
      gridViewPagingController?.appendPage(
        pageItems,
        (pageItems.length >= glavniapiPageSize)
            ? ApiPagingParams(
                nextPageNumber: nextPageMarker.nextPageNumber + 1,
                numItems: newNumItems,
                lastResponse: gridViewApibirResponse,
              )
            : null,
      );
    }).catchError((Object error) {
      if (generation != _requestGeneration) return;
      gridViewPagingController?.error = error;
    });
  }
}
