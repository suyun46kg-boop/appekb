import '../database.dart';

class ListingsTable extends SupabaseTable<ListingsRow> {
  @override
  String get tableName => 'listings';

  @override
  ListingsRow createRow(Map<String, dynamic> data) => ListingsRow(data);
}

class ListingsRow extends SupabaseDataRow {
  ListingsRow(super.data);

  @override
  SupabaseTable get table => ListingsTable();

  String? get id => getField<String>('id');
  set id(String? value) => setField<String>('id', value);

  String? get userId => getField<String>('user_id');
  set userId(String? value) => setField<String>('user_id', value);

  String? get title => getField<String>('title');
  set title(String? value) => setField<String>('title', value);

  String? get description => getField<String>('description');
  set description(String? value) => setField<String>('description', value);

  double? get price => getField<double>('price');
  set price(double? value) => setField<double>('price', value);

  String? get city => getField<String>('city');
  set city(String? value) => setField<String>('city', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get img => getField<String>('img');
  set img(String? value) => setField<String>('img', value);

  /// Все фото по порядку (обложка первой). Колонка может отсутствовать в
  /// базе — тогда пусто, см. lib/services/listing_photos.dart.
  List<String> get images => getListField<String>('images');

  /// URL одного видео (категория Авто). Колонка listings.video на сервере.
  String? get video => getField<String>('video');
  set video(String? value) => setField<String>('video', value);

  int? get categoryId => getField<int>('category_id');
  set categoryId(int? value) => setField<int>('category_id', value);

  String? get phonnumber => getField<String>('phonnumber');
  set phonnumber(String? value) => setField<String>('phonnumber', value);

  String? get categoryName => getField<String>('category_name');
  set categoryName(String? value) => setField<String>('category_name', value);

  int? get paginationId => getField<int>('pagination_id');
  set paginationId(int? value) => setField<int>('pagination_id', value);

  String? get userName => getField<String>('user_name');
  set userName(String? value) => setField<String>('user_name', value);

  String? get moderationStatus => getField<String>('moderation_status');
  set moderationStatus(String? value) =>
      setField<String>('moderation_status', value);

  int? get reportCount => getField<int>('report_count');
  set reportCount(int? value) => setField<int>('report_count', value);

  DateTime? get moderatedAt => getField<DateTime>('moderated_at');
  set moderatedAt(DateTime? value) => setField<DateTime>('moderated_at', value);

  String? get moderationReason => getField<String>('moderation_reason');
  set moderationReason(String? value) =>
      setField<String>('moderation_reason', value);

  /// app — из приложения, parse — парсинг (supabase/listing_feed_layers.sql).
  String? get origin => getField<String>('origin');

  /// Метки Sabr AI (supabase/sabr_ai.sql). Пока SQL не применён — всегда null.
  String? get aiSubtype => getField<String>('ai_subtype');
  String? get aiOfferOrSeek => getField<String>('ai_offer_or_seek');
  String? get aiForWhom => getField<String>('ai_for_whom');
  String? get aiDistrict => getField<String>('ai_district');
  String? get aiConfidence => getField<String>('ai_confidence');
  bool get aiManual => getField<bool>('ai_manual') ?? false;
  DateTime? get aiProcessedAt => getField<DateTime>('ai_processed_at');
}
