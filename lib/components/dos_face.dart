import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Знак Dos Ai — буква D с глазами и маленькой улыбкой, в один цвет.
/// Лицо вырезано насквозь: сквозь него виден фон шапки.
/// Макет: design/ai-assistant/dos-ai-d.html, вариант 1, «Один цвет».
///
/// В покое изредка моргает и смотрит в сторону. Пока [thinking] — смотрит
/// вверх и водит глазами; когда ответ готов — подпрыгивает.
///
/// С [shimmer] буква вместо [color] медленно переливается (главный экран).
/// Макет: design/ai-assistant/dos-ai-light.html, вариант 1.
class DosFace extends StatefulWidget {
  const DosFace({
    super.key,
    this.size = 40,
    this.color = Colors.white,
    this.thinking = false,
    this.shimmer = false,
  });

  final double size;
  final Color color;
  final bool thinking;
  final bool shimmer;

  @override
  State<DosFace> createState() => _DosFaceState();
}

enum _Scene { blink, lookLeft, lookRight }

class _DosFaceState extends State<DosFace> with TickerProviderStateMixin {
  /// Одна сценка в покое; что именно происходит — в [_scene].
  late final _idle = AnimationController(vsync: this);

  /// Переход лица «улыбка → думает».
  late final _mood = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: widget.thinking ? 1 : 0,
  );
  late final _think = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final _joy = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final _flow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );
  late final _repaint =
      Listenable.merge([_idle, _mood, _think, _joy, _flow]);

  final _rng = math.Random();
  _Scene _scene = _Scene.blink;
  Timer? _timer;
  bool _motion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(DosFace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shimmer != widget.shimmer) _syncFlow();
    if (oldWidget.thinking == widget.thinking) return;
    _sync();
    if (!widget.thinking && _motion) _joy.forward(from: 0);
  }

  void _syncFlow() {
    if (!_motion || !widget.shimmer) {
      _flow
        ..stop()
        ..value = 0;
    } else if (!_flow.isAnimating) {
      _flow.repeat();
    }
  }

  void _sync() {
    _timer?.cancel();
    _syncFlow();
    final target = widget.thinking ? 1.0 : 0.0;
    if (!_motion) {
      _mood.value = target;
      for (final c in [_idle, _think, _joy]) {
        c
          ..stop()
          ..value = 0;
      }
      return;
    }
    _mood.animateTo(target);
    if (widget.thinking) {
      _joy.value = 0;
      _idle.value = 0;
      if (!_think.isAnimating) _think.repeat();
    } else {
      _think
        ..stop()
        ..value = 0;
      _armIdle();
    }
  }

  /// 3–7 секунд тишины между сценками, чтобы не отвлекать.
  void _armIdle() {
    _timer = Timer(Duration(milliseconds: 3000 + _rng.nextInt(4000)), () {
      final roll = _rng.nextDouble();
      _scene = roll < 0.7
          ? _Scene.blink
          : roll < 0.85
              ? _Scene.lookLeft
              : _Scene.lookRight;
      _idle
        ..duration = Duration(
          milliseconds: _scene == _Scene.blink ? 220 : 1900,
        )
        ..forward(from: 0);
      _armIdle();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_idle, _mood, _think, _joy, _flow]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _repaint,
          builder: (context, _) => CustomPaint(
            size: Size.square(widget.size),
            painter: _pose(),
          ),
        ),
      ),
    );
  }

  _DosFacePainter _pose() {
    final t = _idle.value;
    final wave = math.sin(t * math.pi);
    // Взгляд: плавно в сторону, пауза, плавно обратно.
    final gaze = Curves.easeInOut.transform((wave * 1.8).clamp(0.0, 1.0));
    return _DosFacePainter(
      color: widget.color,
      flow: widget.shimmer ? _flow.value : null,
      open: _scene == _Scene.blink ? 1 - 0.9 * wave : 1,
      look: switch (_scene) {
        _Scene.lookLeft => -4 * gaze,
        _Scene.lookRight => 4 * gaze,
        _ => 0,
      },
      drift: math.sin(_think.value * 2 * math.pi),
      thinking: Curves.easeInOut.transform(_mood.value),
      joy: math.sin(_joy.value * math.pi),
    );
  }
}

class _DosFacePainter extends CustomPainter {
  const _DosFacePainter({
    required this.color,
    required this.flow,
    required this.open,
    required this.look,
    required this.drift,
    required this.thinking,
    required this.joy,
  });

  final Color color;

  /// 0 … 1 — сдвиг перелива; null — буква в один цвет.
  final double? flow;

  /// 1 — глаза открыты.
  final double open;
  final double look;

  /// -1 … 1 — глаза ходят из стороны в сторону, пока думает.
  final double drift;

  /// 0 — улыбается, 1 — думает.
  final double thinking;

  /// 0 — покой, 1 — верхняя точка прыжка.
  final double joy;

  static final _letter = RRect.fromLTRBAndCorners(
    -36,
    -19,
    38,
    57,
    topLeft: const Radius.circular(10),
    bottomLeft: const Radius.circular(10),
    topRight: const Radius.circular(38),
    bottomRight: const Radius.circular(38),
  );

  // Первый и последний цвет совпадают — перелив идёт по кругу без шва.
  static const _lightColors = [
    Color(0xFFFFFFFF),
    Color(0xFFFFE98F),
    Color(0xFFFFCC00),
    Color(0xFFFF9B7A),
    Color(0xFFFFD3E2),
    Color(0xFFC4ECFF),
    Color(0xFFFFFFFF),
  ];
  static const _lightStops = [0.0, 0.2, 0.38, 0.55, 0.72, 0.86, 1.0];

  Paint _fill() {
    final flow = this.flow;
    if (flow == null) return Paint()..color = color;
    // Полоса цветов длиной 240 под углом 35°.
    final period = Offset.fromDirection(35 * math.pi / 180, 240);
    final start = const Offset(0, 19) + period * flow;
    return Paint()
      ..shader = ui.Gradient.linear(
        start,
        start + period,
        _lightColors,
        _lightStops,
        TileMode.repeated,
      );
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Поле макета: 120×120 с нулём в центре. Слой нужен, чтобы вырезать лицо.
    canvas
      ..saveLayer(Offset.zero & size, Paint())
      ..scale(size.width / 120)
      ..translate(60, 60 - 8 * joy)
      ..scale(1.3)
      ..translate(-1, -19)
      ..drawRRect(_letter, _fill());

    final hole = Paint()..blendMode = BlendMode.clear;
    final line = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;

    final eyes = Offset(1 + look + 4 * drift * thinking, 12 - 5 * thinking);
    for (final x in const [-16.0, 16.0]) {
      final c = eyes + Offset(x, 0);
      if (joy > 0.35) {
        canvas.drawPath(
          Path()
            ..moveTo(c.dx - 7, c.dy + 4)
            ..quadraticBezierTo(c.dx, c.dy - 9, c.dx + 7, c.dy + 4),
          line,
        );
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c, width: 12.5, height: 19 * open),
            const Radius.circular(6.25),
          ),
          hole,
        );
      }
    }

    // Улыбка распрямляется, когда помощник думает.
    Offset mix(Offset smile, Offset flat) =>
        Offset.lerp(smile, flat, thinking)!;
    final a = mix(const Offset(-5.5, 32), const Offset(-4, 35));
    final b = mix(const Offset(1, 38.5), const Offset(1, 35));
    final c = mix(const Offset(7.5, 32), const Offset(6, 35));
    canvas
      ..drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..quadraticBezierTo(b.dx, b.dy, c.dx, c.dy),
        line,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_DosFacePainter old) =>
      old.color != color ||
      old.flow != flow ||
      old.open != open ||
      old.look != look ||
      old.drift != drift ||
      old.thinking != thinking ||
      old.joy != joy;
}
