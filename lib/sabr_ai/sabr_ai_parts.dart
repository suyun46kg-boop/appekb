import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '/components/ekb_play_badge.dart';
import '/services/ekb_image_cache.dart';
import '/services/ekb_image_url.dart';
import '/theme/ekb_typography.dart';
import 'sabr_speech.dart';

/// Цвета экрана Dos Ai: синяя шапка и почти белый фон с мягким светом.
abstract final class SabrColors {
  static const bg = Color(0xFFFCFDFF);
  static const surface = Color(0xFFFFFFFF);
  static const surface2 = Color(0xFFF0F2F5);
  static const line = Color(0xFFE9EDEF);
  static const ink = Color(0xFF111B21);
  static const ink2 = Color(0xFF3B4A54);
  static const muted = Color(0xFF667781);
  static const soft = Color(0xFF8696A0);
  static const icon = Color(0xFFFFFFFF);
  static const geoText = Color(0xFF8A5A00);
  static const geoBg = Color(0xFFFFF3C8);
  static const header = Color(0xFF1A56DB);
  static const mine = Color(0xFFC3D9FF);
  static const send = Color(0xFF1A56DB);

  /// Кнопка отправки, пока поле пустое.
  static const sendIdle = Color(0xFFDCE8FF);
  static const sendIdleIcon = Color(0xFF7C9FE6);
  static const chipLine = Color(0xFFB9C9DE);

  /// Мягкая тень: белое на почти белом фоне иначе теряется.
  static const shadow = Color(0x2E1A3A7A);
}

/// Фон чата «Едва заметный»: бледный синий свет сверху и жёлтый снизу.
/// Макет — design/ai-assistant/dos-ai-soft-light.html.
class SabrChatWallpaper extends StatelessWidget {
  const SabrChatWallpaper({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _SabrWallpaperPainter(),
      child: child,
    );
  }
}

class _SabrWallpaperPainter extends CustomPainter {
  const _SabrWallpaperPainter();

  /// Размер чата в макете.
  static const _design = Size(390, 638);
  static const _radius = 380.0;
  static const _lights = [
    (Offset(30, 60), Color(0xFF8FB4FF), 0.32),
    (Offset(380, 580), Color(0xFFFFD84D), 0.30),
  ];

  /// Плавное угасание света, чтобы не было видно края круга.
  static const _falloff = [1.0, 0.82, 0.5, 0.2, 0.05, 0.0];
  static const _stops = [0.0, 0.2, 0.4, 0.6, 0.8, 1.0];

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.drawRect(area, Paint()..color = SabrColors.bg);
    if (size.isEmpty) return;

    // Как в макете: заполняем весь экран, прижимая рисунок к низу.
    final scale = math.max(
      size.width / _design.width,
      size.height / _design.height,
    );
    final origin = Offset(
      (size.width - _design.width * scale) / 2,
      size.height - _design.height * scale,
    );
    for (final (center, color, strength) in _lights) {
      canvas.drawRect(
        area,
        Paint()
          ..shader = ui.Gradient.radial(
            origin + center * scale,
            _radius * scale,
            [for (final f in _falloff) color.withValues(alpha: strength * f)],
            _stops,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_SabrWallpaperPainter oldDelegate) => false;
}

/// Шрифт с засечками для приветствия. Свой файл не подключаем: на iPhone
/// это Georgia, на Android — системный serif (оба с кириллицей).
TextStyle sabrSerif({
  required double fontSize,
  Color color = SabrColors.ink,
  FontStyle? fontStyle,
  double height = 1.15,
}) =>
    TextStyle(
      fontFamily: 'Georgia',
      fontFamilyFallback: const ['serif', 'Noto Serif', 'Times New Roman'],
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
      fontStyle: fontStyle,
      height: height,
      letterSpacing: -0.3,
      color: color,
    );

/// Появление снизу, как `@keyframes rise` в макете.
class SabrRise extends StatelessWidget {
  const SabrRise({super.key, required this.child, this.delay = Duration.zero});

  final Widget child;
  final Duration delay;

  static const _duration = Duration(milliseconds: 280);

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final total = _duration + delay;
    final start = delay.inMilliseconds / total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(start, 1, curve: Curves.easeOut),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Ответ, который «печатается». Жирное размечено `**так**`.
class SabrTypedText extends StatefulWidget {
  const SabrTypedText({
    super.key,
    required this.paragraphs,
    required this.animate,
    this.onDone,
  });

  final List<String> paragraphs;

  /// false — текст уже был показан, печатать заново не нужно.
  final bool animate;
  final VoidCallback? onDone;

  @override
  State<SabrTypedText> createState() => _SabrTypedTextState();
}

class _SabrTypedTextState extends State<SabrTypedText>
    with SingleTickerProviderStateMixin {
  /// Абзацы → куски (текст, жирный).
  late final List<List<(String, bool)>> _parsed = [
    for (final paragraph in widget.paragraphs) _parse(paragraph),
  ];
  late final int _total = _parsed.fold(
    0,
    (sum, parts) => sum + parts.fold(0, (s, part) => s + part.$1.length),
  );
  late final AnimationController _controller = AnimationController(
    vsync: this,
    // Как в макете: 3 буквы за 14 мс, но длинный ответ не дольше 2,4 с.
    duration: Duration(milliseconds: (_total * 14 / 3).round().clamp(1, 2400)),
  );

  static List<(String, bool)> _parse(String text) {
    final pieces = text.split('**');
    return [
      for (var i = 0; i < pieces.length; i++)
        if (pieces[i].isNotEmpty) (pieces[i], i.isOdd),
    ];
  }

  @override
  void initState() {
    super.initState();
    if (!widget.animate) {
      _controller.value = 1;
      return;
    }
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onDone?.call();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1;
        widget.onDone?.call();
      } else {
        _controller.forward();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = EkbTypography.inter(
      fontSize: 15.5,
      height: 1.6,
      color: SabrColors.ink,
    );
    final bold = base.copyWith(fontWeight: FontWeight.w700);
    final fullText = widget.paragraphs.join('\n').replaceAll('**', '');

    return Semantics(
      // Читалке экрана — сразу весь ответ, а не по три буквы.
      label: fullText,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            var left = (_controller.value * _total).ceil();
            final children = <Widget>[];
            for (final parts in _parsed) {
              if (left <= 0) break;
              final spans = <TextSpan>[];
              for (final (text, isBold) in parts) {
                if (left <= 0) break;
                final shown =
                    text.length <= left ? text : text.substring(0, left);
                left -= shown.length;
                spans.add(TextSpan(text: shown, style: isBold ? bold : null));
              }
              children.add(Padding(
                padding: EdgeInsets.only(top: children.isEmpty ? 0 : 10),
                child: Text.rich(TextSpan(style: base, children: spans)),
              ));
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            );
          },
        ),
      ),
    );
  }
}

/// «Думаю»: три серые строки, которые мягко мерцают.
class SabrThinkingLines extends StatefulWidget {
  const SabrThinkingLines({super.key});

  @override
  State<SabrThinkingLines> createState() => _SabrThinkingLinesState();
}

class _SabrThinkingLinesState extends State<SabrThinkingLines>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 0.5;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget line(double widthFactor) => FractionallySizedBox(
          widthFactor: widthFactor,
          alignment: Alignment.centerLeft,
          child: Container(
            height: 12,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: SabrColors.surface2,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        );
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1).animate(_controller),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [line(0.92), line(0.78), line(0.55)],
      ),
    );
  }
}

/// Строка «что я понял»: «Центр · тип неясен». Просто текст: таблетки
/// выглядели как кнопки, но не нажимались.
class SabrSlots extends StatelessWidget {
  const SabrSlots({super.key, required this.slots});

  final List<SabrSlot> slots;

  static String _capitalize(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          for (final (index, slot) in slots.indexed) ...[
            if (index > 0) const TextSpan(text: ' · '),
            if (slot.missing)
              TextSpan(
                text: index == 0
                    ? '${slot.label} ${slot.value}'
                    : '${slot.label.toLowerCase()} ${slot.value}',
              )
            else
              TextSpan(
                text: index == 0 ? _capitalize(slot.value) : slot.value,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: SabrColors.ink,
                ),
              ),
          ],
        ],
      ),
      style: EkbTypography.inter(
        fontSize: 13,
        height: 1.35,
        color: SabrColors.muted,
      ),
    );
  }
}

/// Чип-переключатель под ответом: «До 10 000 ₽», «С жильём».
class SabrChip extends StatelessWidget {
  const SabrChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        // Белый фон: на обоях чата прозрачный чип не похож на кнопку.
        color: selected ? SabrColors.send : Colors.white,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? SabrColors.send : SabrColors.chipLine,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            // Палец попадает: высота не меньше 40, отступы между чипами — 8.
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: EkbTypography.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: selected ? Colors.white : SabrColors.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Блок «пусто»: пунктирная рамка, заголовок и подсказка.
class SabrEmptyBox extends StatelessWidget {
  const SabrEmptyBox({super.key, required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _DashedBoxPainter(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: EkbTypography.inter(
                fontSize: 14.5,
                height: 1.45,
                color: SabrColors.ink2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              hint,
              style: EkbTypography.inter(
                fontSize: 12.5,
                height: 1.4,
                color: SabrColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedBoxPainter extends CustomPainter {
  const _DashedBoxPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.5),
      const Radius.circular(14),
    );
    canvas.drawRRect(box, Paint()..color = Colors.white);
    final stroke = Paint()
      ..color = SabrColors.soft
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in (Path()..addRRect(box)).computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 7) {
        canvas.drawPath(metric.extractPath(at, at + 4), stroke);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBoxPainter oldDelegate) => false;
}

/// Карточка объявления в ответе: фото слева, справа название → цена →
/// адрес → (метка района, дата).
class SabrListingCard extends StatelessWidget {
  const SabrListingCard({
    super.key,
    required this.title,
    required this.onTap,
    this.imageUrl,
    this.tag,
    this.priceLabel,
    this.address,
    this.badge,
    this.timeLabel,
  });

  final String title;
  final String? imageUrl;

  /// Метка на фото: «Комната», «Койка».
  final String? tag;

  /// null — цены нет, строку не показываем.
  final String? priceLabel;
  final String? address;

  /// Жёлтая метка: «В этом районе», «Новое».
  final String? badge;
  final String? timeLabel;
  final VoidCallback onTap;

  static const _photoWidth = 92.0;

  @override
  Widget build(BuildContext context) {
    final tag = this.tag;
    final priceLabel = this.priceLabel;
    final address = this.address;
    final badge = this.badge;
    final timeLabel = this.timeLabel;

    final card = Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 104),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: _photoWidth,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      EkbVideoCover(
                        imageUrl: imageUrl,
                        badgeSize: 34,
                        child: _Photo(url: imageUrl),
                      ),
                      if (tag != null)
                        Positioned(
                          left: 6,
                          top: 6,
                          child: DecoratedBox(
                            decoration: const ShapeDecoration(
                              color: Colors.white,
                              shape: StadiumBorder(),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              child: Text(
                                tag,
                                style: EkbTypography.inter(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: SabrColors.ink2,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: EkbTypography.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                            color: SabrColors.ink,
                          ),
                        ),
                        if (priceLabel != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            priceLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: EkbTypography.inter(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.1,
                              color: SabrColors.ink,
                            ),
                          ),
                        ],
                        if (address != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: EkbTypography.inter(
                              fontSize: 12,
                              height: 1.3,
                              color: SabrColors.muted,
                            ),
                          ),
                        ],
                        if (badge != null || timeLabel != null) ...[
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Expanded(
                                child: badge == null
                                    ? const SizedBox.shrink()
                                    : Align(
                                        alignment: Alignment.centerLeft,
                                        child: DecoratedBox(
                                          decoration: const ShapeDecoration(
                                            color: SabrColors.geoBg,
                                            shape: StadiumBorder(),
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            child: Text(
                                              badge,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: EkbTypography.inter(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w600,
                                                color: SabrColors.geoText,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                              if (timeLabel != null)
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: Text(
                                    timeLabel,
                                    style: EkbTypography.inter(
                                      fontSize: 11.5,
                                      color: SabrColors.soft,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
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

    // Та же мягкая тень, что у сообщений: у Material она плотнее снизу.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: SabrColors.shadow,
            blurRadius: 6,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: card,
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.url});

  final String? url;

  static const _placeholder = ColoredBox(
    color: Color(0xFFF0F2F5),
    child: Center(
      child: Icon(Icons.image_outlined, size: 28, color: SabrColors.soft),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final original = url?.trim() ?? '';
    if (original.isEmpty) return _placeholder;

    final cacheWidth = (SabrListingCard._photoWidth *
            2 *
            MediaQuery.devicePixelRatioOf(context))
        .round();
    Widget image(String src, Widget Function() onFail) => CachedNetworkImage(
          imageUrl: src,
          cacheManager: EkbImageCacheManager.instance,
          fit: BoxFit.cover,
          memCacheWidth: cacheWidth,
          fadeInDuration: const Duration(milliseconds: 200),
          placeholder: (_, __) => const ColoredBox(color: SabrColors.surface),
          errorWidget: (_, __, ___) => onFail(),
        );

    // Маленькая копия с сервера → оригинал → заглушка.
    final thumb = ekbStorageThumbUrl(original);
    if (thumb.isEmpty || thumb == original) {
      return image(original, () => _placeholder);
    }
    return image(thumb, () => image(original, () => _placeholder));
  }
}
