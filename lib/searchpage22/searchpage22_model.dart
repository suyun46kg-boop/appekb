import '/backend/supabase/supabase.dart';
import '/flutter_flow/flutter_flow_util.dart';
import 'searchpage22_widget.dart' show Searchpage22Widget;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sorting options for the search results.
enum SearchSort {
  relevance,
  newest,
  priceAsc,
  priceDesc,
}

extension SearchSortX on SearchSort {
  String label(BuildContext context) {
    final l = FFLocalizations.of(context);
    switch (this) {
      case SearchSort.relevance:
        return l.getText('srchsl1');
      case SearchSort.newest:
        return l.getText('srchsl2');
      case SearchSort.priceAsc:
        return l.getText('srchsl3');
      case SearchSort.priceDesc:
        return l.getText('srchsl4');
    }
  }

  String shortLabel(BuildContext context) {
    final l = FFLocalizations.of(context);
    switch (this) {
      case SearchSort.relevance:
        return l.getText('srchss1');
      case SearchSort.newest:
        return l.getText('srchss2');
      case SearchSort.priceAsc:
        return l.getText('srchss3');
      case SearchSort.priceDesc:
        return l.getText('srchss4');
    }
  }

  /// Value passed to the `search_listings` RPC `sort_option` argument.
  String get rpcValue {
    switch (this) {
      case SearchSort.relevance:
        return 'relevance';
      case SearchSort.newest:
        return 'newest';
      case SearchSort.priceAsc:
        return 'price_asc';
      case SearchSort.priceDesc:
        return 'price_desc';
    }
  }
}

class Searchpage22Model extends FlutterFlowModel<Searchpage22Widget> {
  /// State fields for the search page.

  // Search text field.
  FocusNode? textFieldFocusNode;
  TextEditingController? textController;
  String? Function(BuildContext, String?)? textControllerValidator;

  /// The query that has actually been committed for searching (Enter / tap).
  String activeQuery = '';

  /// The current (debounced) text being typed. Drives the suggestions list.
  String typedText = '';

  /// Autocomplete suggestions for the current [typedText].
  List<String> suggestions = [];

  /// Whether a suggestions request is currently in flight.
  bool loadingSuggestions = false;

  /// Monotonic token used to discard stale (out-of-order) suggestion responses.
  int suggestionRequestId = 0;

  /// Recent searches kept for the lifetime of this page.
  final List<String> recentSearches = [];

  // ---- Filters & sorting ----------------------------------------------------

  SearchSort sort = SearchSort.relevance;
  double? priceMin;
  double? priceMax;
  String? filterCity;
  int? filterCategoryId;
  String? filterCategoryName;

  /// Cached filter option data (loaded lazily the first time the sheet opens).
  List<String> cities = [];
  List<CategoriesRow> categories = [];
  bool filterOptionsLoaded = false;

  int get activeFilterCount {
    var count = 0;
    if (priceMin != null || priceMax != null) count++;
    if (filterCity != null && filterCity!.isNotEmpty) count++;
    if (filterCategoryId != null) count++;
    return count;
  }

  void resetFilters() {
    priceMin = null;
    priceMax = null;
    filterCity = null;
    filterCategoryId = null;
    filterCategoryName = null;
    sort = SearchSort.relevance;
  }

  /// Removes characters that would break a PostgREST `or(...)` filter string
  /// or act as unintended `ilike` wildcards, preventing filter injection.
  String sanitizeQuery(String input) {
    return input
        .replaceAll('\\', '')
        .replaceAll('%', '')
        .replaceAll('_', '')
        .replaceAll(',', ' ')
        .replaceAll('(', ' ')
        .replaceAll(')', ' ')
        .trim();
  }

  void addRecentSearch(String term) {
    final value = term.trim();
    if (value.isEmpty) {
      return;
    }
    recentSearches.removeWhere((e) => e.toLowerCase() == value.toLowerCase());
    recentSearches.insert(0, value);
    if (recentSearches.length > 8) {
      recentSearches.removeRange(8, recentSearches.length);
    }
    saveRecentSearches();
  }

  /// «Недавние» сохраняются на устройстве: вкладка «Найти» пересоздаётся
  /// при каждом переключении, и раньше история всегда была пустой.
  static const _recentKey = 'search_recent_v1';

  Future<void> loadRecentSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Сливаем с тем, что пользователь успел найти, пока читали.
      for (final term in prefs.getStringList(_recentKey) ?? const <String>[]) {
        if (recentSearches.length >= 8) break;
        if (!recentSearches.any((e) => e.toLowerCase() == term.toLowerCase())) {
          recentSearches.add(term);
        }
      }
    } catch (_) {}
  }

  /// При выходе из аккаунта: история поиска не должна достаться
  /// следующему человеку на этом телефоне.
  static Future<void> clearStoredRecentSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_recentKey);
    } catch (_) {}
  }

  Future<void> saveRecentSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentKey, List<String>.of(recentSearches));
    } catch (_) {}
  }

  @override
  void initState(BuildContext context) {}

  @override
  void dispose() {
    textFieldFocusNode?.dispose();
    textController?.dispose();
  }
}
