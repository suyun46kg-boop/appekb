import '/backend/supabase/supabase.dart';
import 'sabr_query.dart';
import 'sabr_results.dart';

/// Серверный Dos Ai включён всегда: чат ходит в edge-функцию `sabr-chat`.
/// Выключить можно только сборкой `--dart-define=EKB_SABR_SERVER=false`.
/// Разметку объявлений Dos Ai не делает — метки пишет другой агент.
const bool kSabrServerEnabled =
    bool.fromEnvironment('EKB_SABR_SERVER', defaultValue: true);

/// Ответ сервера Sabr AI.
class SabrServerReply {
  const SabrServerReply({
    required this.paragraphs,
    required this.results,
    required this.query,
    this.foundLabel = '',
    this.provider = 'stub',
    this.askType = false,
    this.chatOnly = false,
  });

  final List<String> paragraphs;
  final SabrResults results;
  final SabrQuery query;
  final String foundLabel;
  final String provider;
  final bool askType;

  /// true — человек просто общался, объявления не искали.
  final bool chatOnly;
}

/// Вызов `sabr-chat`. При ошибке сети / 404 кидает — вызывающий откатывается
/// на правила на телефоне.
abstract final class SabrServer {
  // Cloud.ru GigaChat часто отвечает 10–20+ с; короткий timeout = откат на заглушку.
  static const _timeout = Duration(seconds: 55);

  static Future<SabrServerReply> chat({
    required String message,
    required bool ky,
    SabrQuery? previous,
    List<Map<String, String>> history = const [],
    List<String> seenIds = const [],
    List<Map<String, String>> shownListings = const [],
  }) async {
    final response = await SupaFlow.client.functions
        .invoke(
          'sabr-chat',
          body: {
            'message': message,
            'locale': ky ? 'ky' : 'ru',
            'history': history,
            'conditions': _conditions(previous),
            'seen_ids': seenIds,
            'shown_listings': shownListings,
          },
        )
        .timeout(_timeout);

    final data = response.data;
    if (data is! Map) {
      throw StateError('sabr-chat: empty response');
    }
    if (data['error'] != null) {
      throw StateError('sabr-chat: ${data['error']}');
    }

    final listings = <SabrItem>[
      for (final row in (data['listings'] as List? ?? const []))
        if (row is Map)
          SabrItem(ListingsRow(Map<String, dynamic>.from(row))),
    ];
    final conditions = data['conditions'];
    final query = _queryFrom(conditions is Map ? conditions : const {}, previous);
    final choices = data['choices'] as List? ?? const [];

    return SabrServerReply(
      paragraphs: [
        for (final p in (data['paragraphs'] as List? ?? const []))
          if (p is String && p.isNotEmpty) p,
      ],
      results: SabrResults(
        items: listings,
        districtEmpty: data['district_empty'] == true,
      ),
      query: query,
      foundLabel: '${data['found_label'] ?? ''}',
      provider: '${data['provider'] ?? 'stub'}',
      askType: choices.isNotEmpty,
      chatOnly: data['intent'] == 'chat',
    );
  }

  static Map<String, Object?> _conditions(SabrQuery? q) {
    if (q == null) return const {};
    return {
      'topic': q.topic.name,
      'subtype': switch (q.housingType) {
        HousingType.bed => 'bed',
        HousingType.room => 'room',
        HousingType.flat => 'flat',
        null => null,
      },
      'district': q.district?.id,
      'for_whom': q.forWhom,
      'offer_or_seek': q.offerOrSeek,
      'search_text': q.terms.isEmpty ? null : q.terms.join(' '),
      'max_price': q.maxPrice,
    };
  }

  static SabrQuery _queryFrom(Map conditions, SabrQuery? previous) {
    final topic = switch ('${conditions['topic']}') {
      'job' => SabrTopic.job,
      'housing' => SabrTopic.housing,
      'taxi' => SabrTopic.taxi,
      'auto' => SabrTopic.auto,
      'services' => SabrTopic.services,
      'sell' => SabrTopic.sell,
      _ => SabrTopic.other,
    };
    final subtype = switch ('${conditions['subtype']}') {
      'bed' => HousingType.bed,
      'room' => HousingType.room,
      'flat' || 'studio' => HousingType.flat,
      _ => null,
    };
    final districtId = conditions['district']?.toString();
    SabrDistrict? district;
    if (districtId != null) {
      for (final d in kSabrDistricts) {
        if (d.id == districtId) {
          district = d;
          break;
        }
      }
    }
    final searchText = '${conditions['search_text'] ?? ''}'.trim();
    final terms = searchText.isNotEmpty
        ? searchText
            .split(RegExp(r'\s+'))
            .where((w) => w.length >= 2)
            .take(6)
            .toList()
        : (previous?.terms ?? const <String>[]);
    return SabrQuery(
      topic: topic,
      housingType:
          topic == SabrTopic.housing ? (subtype ?? previous?.housingType) : null,
      district: district ?? previous?.district,
      maxPrice: conditions['max_price'] is num
          ? (conditions['max_price'] as num).toInt()
          : previous?.maxPrice,
      jobHousing: previous?.jobHousing ?? false,
      jobNoExperience: previous?.jobNoExperience ?? false,
      jobMeals: previous?.jobMeals ?? false,
      terms: terms,
      refinement: previous != null,
      offerOrSeek: conditions['offer_or_seek']?.toString() ?? previous?.offerOrSeek,
      forWhom: conditions['for_whom']?.toString() ?? previous?.forWhom,
    );
  }
}
