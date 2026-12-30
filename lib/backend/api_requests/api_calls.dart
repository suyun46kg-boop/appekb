import 'dart:convert';
import 'package:flutter/foundation.dart';

import 'api_manager.dart';

export 'api_manager.dart' show ApiCallResponse;

const _kPrivateApiFunctionName = 'ffPrivateApiCall';

class ApibirCall {
  static Future<ApiCallResponse> call({
    int? offset = 0,
    String? categoryId = 'eq.4',
  }) async {
    return ApiManager.instance.makeApiCall(
      callName: 'apibir',
      apiUrl: 'https://ekbkyrgyz.site/rest/v1/listings_feed',
      callType: ApiCallType.GET,
      headers: {
        'apikey':
            'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJyb2xlIjoiYW5vbiIsImlzcyI6InN1cGFiYXNlIiwiaWF0IjoxNzg0NjMzOTU2LCJleHAiOjE5NDIzMTM5NTZ9.rYqfuiB6GTNYCv1aQjPlkMQIg5XD8K-coQ3VShOsS-I',
        'Authorization':
            'bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJyb2xlIjoiYW5vbiIsImlzcyI6InN1cGFiYXNlIiwiaWF0IjoxNzg0NjMzOTU2LCJleHAiOjE5NDIzMTM5NTZ9.rYqfuiB6GTNYCv1aQjPlkMQIg5XD8K-coQ3VShOsS-I',
      },
      params: {
        'limit': glavniapiPageSize,
        'offset': offset,
        // user_id — чтобы скрывать объявления заблокированных продавцов.
        'select': kFeedSelect,
        'category_id': categoryId,
        'order': kFeedOrder,
      },
      returnBody: true,
      encodeBodyUtf8: false,
      decodeUtf8: false,
      cache: false,
      isStreamingApi: false,
      alwaysAllowBody: false,
    );
  }
}

/// Лента (supabase/listing_feed_layers.sql): 1 ручной Топ → 2 «Поделиться»
/// → 3 свежие из приложения (3 дня) → 4 парсинг и старые. Значок «Топ» —
/// когда listing_pins не null.
const String kFeedSelect =
    'id,price,title,img,description,created_at,sort_at,category_id,user_id,'
    'origin,feed_layer,pin_position,listing_pins';
const String kFeedOrder =
    'feed_layer.asc,pin_position.asc.nullslast,sort_at.desc';

/// Listings per page in the home feed. 5 caused a network round-trip every
/// couple of rows; 20 keeps scrolling smooth and is still a small payload.
const int glavniapiPageSize = 20;

class GlavniapiCall {
  static Future<ApiCallResponse> call({
    int? offsetl = 0,
  }) async {
    return ApiManager.instance.makeApiCall(
      callName: 'glavniapi',
      apiUrl: 'https://ekbkyrgyz.site/rest/v1/listings_feed',
      callType: ApiCallType.GET,
      headers: {
        'apikey':
            'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJyb2xlIjoiYW5vbiIsImlzcyI6InN1cGFiYXNlIiwiaWF0IjoxNzg0NjMzOTU2LCJleHAiOjE5NDIzMTM5NTZ9.rYqfuiB6GTNYCv1aQjPlkMQIg5XD8K-coQ3VShOsS-I',
        'Authorization':
            'bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJyb2xlIjoiYW5vbiIsImlzcyI6InN1cGFiYXNlIiwiaWF0IjoxNzg0NjMzOTU2LCJleHAiOjE5NDIzMTM5NTZ9.rYqfuiB6GTNYCv1aQjPlkMQIg5XD8K-coQ3VShOsS-I',
      },
      params: {
        'limit': glavniapiPageSize,
        'offset': offsetl,
        // user_id — чтобы скрывать объявления заблокированных продавцов.
        'select': kFeedSelect,
        'order': kFeedOrder,
      },
      returnBody: true,
      encodeBodyUtf8: false,
      decodeUtf8: false,
      cache: false,
      isStreamingApi: false,
      alwaysAllowBody: false,
    );
  }
}

class ApiPagingParams {
  int nextPageNumber = 0;
  int numItems = 0;
  dynamic lastResponse;

  ApiPagingParams({
    required this.nextPageNumber,
    required this.numItems,
    required this.lastResponse,
  });

  @override
  String toString() =>
      'PagingParams(nextPageNumber: $nextPageNumber, numItems: $numItems, lastResponse: $lastResponse,)';
}

String _toEncodable(dynamic item) {
  return item;
}

String _serializeList(List? list) {
  list ??= <String>[];
  try {
    return json.encode(list, toEncodable: _toEncodable);
  } catch (_) {
    if (kDebugMode) {
      print("List serialization failed. Returning empty list.");
    }
    return '[]';
  }
}

String _serializeJson(dynamic jsonVar, [bool isList = false]) {
  jsonVar ??= (isList ? [] : {});
  try {
    return json.encode(jsonVar, toEncodable: _toEncodable);
  } catch (_) {
    if (kDebugMode) {
      print("Json serialization failed. Returning empty json.");
    }
    return isList ? '[]' : '{}';
  }
}
