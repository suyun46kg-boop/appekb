import 'package:flutter/material.dart';

import '/backend/category_utils.dart';
import '/flutter_flow/flutter_flow_util.dart';

/// Обложка объявления без фото в стиле «минимализм»: фон разделён наискосок
/// на светлый оттенок цвета категории и белый, сверху цветная точка и
/// название категории, внизу — название объявления.
/// Макет: design/listing-card/no_photo_backgrounds.html, вариант 28.
class EkbGeneratedCover extends StatelessWidget {
  const EkbGeneratedCover({
    super.key,
    required this.title,
    this.description,
    this.categoryId,
  });

  final String title;
  final String? description;
  final int? categoryId;

  @override
  Widget build(BuildContext context) {
    final id = categoryId;
    if (id == null || kCategoryIconAssets.containsKey(id)) {
      return _build(context, CategoryParents.rootOf(id));
    }
    // Подкатегория: ждём карту родителей, категория может уточниться.
    CategoryParents.ensureLoaded();
    return ValueListenableBuilder<Map<int, int>>(
      valueListenable: CategoryParents.parents,
      builder: (context, _, __) => _build(context, CategoryParents.rootOf(id)),
    );
  }

  Widget _build(BuildContext context, int? rootId) {
    final kind = CoverKind.pick(title, description ?? '', categoryId, rootId);
    final label = FFLocalizations.of(context)
        .getVariableText(ruText: kind.ru, kyText: kind.ky);

    // Фон светлый — сердечко «Избранное» на нём тёмное (см. EkbListingCard).
    final tint = Color.lerp(kind.color, Colors.white, 0.9)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          // Как CSS linear-gradient(160deg, …): граница идёт наискосок,
          // оттенок — сверху слева, белое — снизу справа.
          begin: const Alignment(-0.34, -1),
          end: const Alignment(0.34, 1),
          stops: const [0, 0.55, 0.55, 1],
          colors: [tint, tint, Colors.white, Colors.white],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              // Справа — кнопка «Избранное».
              padding: const EdgeInsets.only(right: 28),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: kind.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        height: 14 / 11,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            Text(
              title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                height: 20 / 16,
                letterSpacing: -0.2,
                // Мягкий тёмно-серый, а не почти чёрный.
                color: Color(0xFF1C2029),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Вид объявления: подпись категории и цвет точки.
class CoverKind {
  const CoverKind(this.ru, this.ky, this.color);

  final String ru;
  final String ky;
  final Color color;

  static const flat = CoverKind('Квартира', 'Батир', Color(0xFF3668BD));
  static const room = CoverKind('Комната', 'Бөлмө', Color(0xFF7254AE));
  static const avia =
      CoverKind('Авиабилеты', 'Авиабилеттер', Color(0xFF3690C2));
  static const autoRent =
      CoverKind('Аренда авто', 'Авто ижарасы', Color(0xFFC27237));
  static const auto = CoverKind('Авто', 'Унаа', Color(0xFFC27237));
  static const work = CoverKind('Работа', 'Жумуш', Color(0xFF2C9173));
  static const build = CoverKind('Стройка', 'Курулуш', Color(0xFFAD6D41));
  static const taxi = CoverKind('Такси', 'Такси', Color(0xFFC9A227));
  static const services = CoverKind('Услуги', 'Кызматтар', Color(0xFF3690C2));
  static const beauty = CoverKind('Красота', 'Сулуулук', Color(0xFFC2507E));
  static const kids = CoverKind('Детям', 'Балдарга', Color(0xFFD0574B));
  static const sale = CoverKind('Продажа', 'Сатуу', Color(0xFF2A9DB5));
  static const fromKg =
      CoverKind('Из Кыргызстана', 'Кыргызстандан', Color(0xFFC9603A));
  static const hotel = CoverKind('Гостиница', 'Мейманкана', Color(0xFF8A57C2));
  static const fun = CoverKind('Развлечения', 'Көңүл ачуу', Color(0xFFC9962A));
  static const other = CoverKind('Объявление', 'Жарыя', Color(0xFF9CA3AF));

  /// Вид по смыслу объявления, затем по категории.
  static CoverKind pick(
      String title, String description, int? categoryId, int? rootId) {
    final t = title.toLowerCase();
    final all = '$t ${description.toLowerCase()}';
    if (rootId == 14 || t.contains('такси')) return taxi;
    if (all.contains('авиа') || t.contains('билет')) return avia;
    if (categoryId == 105 ||
        (rootId == 1 && (all.contains('аренд') || all.contains('прокат')))) {
      return autoRent;
    }
    if (rootId == 1) return auto;
    // «Комната берилет» — комната; «2 комнатная квартира» — квартира.
    if (RegExp(r'комнат(а|у|ы)?(\s|$)|бөлмө').hasMatch(t)) return room;
    if (rootId == 3 || rootId == 12 && t.contains('квартир')) return flat;
    if (rootId == 6 ||
        RegExp('каменщ|строит|стройк|бригад|ремонт').hasMatch(t)) {
      return build;
    }
    if (rootId == 2 || rootId == 5) return work;
    return switch (rootId) {
      4 => services,
      7 => beauty,
      8 => kids,
      9 => sale,
      11 => fromKg,
      12 => hotel,
      13 => fun,
      _ => other,
    };
  }
}
