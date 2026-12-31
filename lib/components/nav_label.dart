import 'package:flutter/material.dart';

import '/flutter_flow/internationalization.dart';

/// Подпись кнопки меню. Длинная («Уведомления») сжимается по ширине, но
/// занимает ту же высоту и стоит на той же линии, что и соседние, — иначе
/// иконка и текст кнопки съезжали относительно остальных.
class NavLabel extends StatelessWidget {
  const NavLabel(this.label, {super.key, required this.style});

  final String label;
  final TextStyle style;

  /// Базовая линия Inter — на 80% высоты строки. Сжатие вокруг этой точки
  /// оставляет её на месте.
  static const _baseline = Alignment(0, 0.6);

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Держит полную высоту строки (с учётом размера шрифта в системе).
        ExcludeSemantics(
          child: SizedBox(
            width: double.infinity,
            child: Text(' ', maxLines: 1, style: style),
          ),
        ),
        Positioned.fill(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: _baseline,
            child: Text(label, maxLines: 1, style: style),
          ),
        ),
      ],
    );
  }
}

/// Красная точка в углу иконки меню. Размер и место иконки не меняет.
class NavDot extends StatelessWidget {
  const NavDot({super.key, required this.visible, required this.child});

  final bool visible;
  final Widget child;

  static const dotKey = ValueKey('nav-dot');

  @override
  Widget build(BuildContext context) {
    if (!visible) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: 0,
          right: 0,
          child: Semantics(
            label: FFLocalizations.of(context)
                .getVariableText(ruText: 'Есть новое', kyText: 'Жаңысы бар'),
            child: Container(
              key: dotKey,
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
