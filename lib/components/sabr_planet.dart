import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Знак Sabr / Dos Ai — полосатая планета с глазами.
///
/// [lookAround]: изредка взгляд влево/вправо и моргание — с длинными паузами.
class SabrPlanet extends StatefulWidget {
  const SabrPlanet({
    super.key,
    this.size = 48,
    this.blinkEvery = const Duration(milliseconds: 3600),
    this.blink = true,
    this.showFloorShadow = true,
    this.lookAround = false,
  });

  final double size;
  final Duration blinkEvery;
  final bool blink;
  final bool showFloorShadow;

  /// Смотрит в сторону и моргает; между сценами длинная случайная тишина.
  final bool lookAround;

  @override
  State<SabrPlanet> createState() => _SabrPlanetState();
}

class _SabrPlanetState extends State<SabrPlanet>
    with TickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final AnimationController _look = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 720),
  );
  double _lookFrom = 0;
  double _lookTo = 0;

  Timer? _timer;
  final _rng = math.Random();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(SabrPlanet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.blink != widget.blink ||
        oldWidget.blinkEvery != widget.blinkEvery ||
        oldWidget.lookAround != widget.lookAround) {
      _schedule();
    }
  }

  bool get _motionOk {
    if (!mounted) return false;
    if (!TickerMode.valuesOf(context).enabled) return false;
    if (MediaQuery.disableAnimationsOf(context)) return false;
    return true;
  }

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    if (!widget.blink) return;

    if (widget.lookAround) {
      _timer = Timer(
        Duration(milliseconds: 2500 + _rng.nextInt(2500)),
        _runScene,
      );
      return;
    }

    _timer = Timer.periodic(widget.blinkEvery, (_) {
      if (!_motionOk) return;
      _blink.forward(from: 0);
    });
  }

  /// Как idle у Grok: чаще тихое моргание, реже — взгляд в сторону.
  Future<void> _runScene() async {
    if (!_motionOk || _busy) {
      _armIdle();
      return;
    }
    _busy = true;
    try {
      final roll = _rng.nextDouble();
      if (roll < 0.55) {
        // Просто моргнул.
        await _blink.forward(from: 0);
        if (_rng.nextDouble() < 0.25) {
          await Future<void>.delayed(const Duration(milliseconds: 90));
          if (!_motionOk) return;
          await _blink.forward(from: 0);
        }
      } else if (roll < 0.85) {
        // Взгляд в одну сторону и обратно.
        final dir = _rng.nextBool() ? -1.0 : 1.0;
        await _animateLook(dir);
        await Future<void>.delayed(Duration(milliseconds: 1100 + _rng.nextInt(700)));
        if (!_motionOk) return;
        await _animateLook(0);
        await Future<void>.delayed(const Duration(milliseconds: 180));
        if (!_motionOk) return;
        await _blink.forward(from: 0);
      } else {
        // Редко: влево → вправо → центр.
        await _animateLook(-1);
        await Future<void>.delayed(Duration(milliseconds: 800 + _rng.nextInt(400)));
        if (!_motionOk) return;
        await _animateLook(1);
        await Future<void>.delayed(Duration(milliseconds: 900 + _rng.nextInt(500)));
        if (!_motionOk) return;
        await _animateLook(0);
      }
    } finally {
      _busy = false;
      _armIdle();
    }
  }

  void _armIdle() {
    _timer?.cancel();
    if (!widget.blink || !widget.lookAround || !mounted) return;
    // 3–9 с — живой, но не метроном.
    _timer = Timer(
      Duration(milliseconds: 3000 + _rng.nextInt(6000)),
      _runScene,
    );
  }

  Future<void> _animateLook(double target) async {
    _lookFrom = _lookTo;
    _lookTo = target;
    await _look.forward(from: 0);
  }

  double get _lookAmount {
    final t = Curves.easeInOutCubic.transform(_look.value.clamp(0.0, 1.0));
    return _lookFrom + (_lookTo - _lookFrom) * t;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _blink.dispose();
    _look.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: widget.size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                painter: _PlanetBodyPainter(
                  showFloorShadow: widget.showFloorShadow,
                ),
              ),
            ),
            RepaintBoundary(
              child: AnimatedBuilder(
                animation: Listenable.merge([_blink, _look]),
                builder: (context, _) => CustomPaint(
                  painter: _PlanetEyesPainter(
                    blink: _blink.value,
                    look: widget.lookAround ? _lookAmount : 0,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _field = 200.0;
const _center = Offset(100, 100);
const _radius = 68.0;
const _ink = Color(0xFF091717);

class _PlanetBodyPainter extends CustomPainter {
  const _PlanetBodyPainter({this.showFloorShadow = true});

  final bool showFloorShadow;

  static const _bands = <(double, double, Color)>[
    (24, 24, Color(0xFFFFE9A0)),
    (48, 16, Color(0xFFE07A3E)),
    (64, 22, Color(0xFFFFCC00)),
    (86, 14, Color(0xFF5B8A8A)),
    (100, 24, Color(0xFFFFD84A)),
    (124, 16, Color(0xFF7A2E3D)),
    (140, 40, Color(0xFFE07A3E)),
  ];

  static const _soft = 5.0;

  static Shader _bandsShader() {
    const top = 16.0;
    const bottom = 180.0;
    double at(double y) => (y - top) / (bottom - top);

    final colors = <Color>[const Color(0xFFFFCC00)];
    final stops = <double>[0];
    for (final (start, _, color) in _bands) {
      colors
        ..add(colors.last)
        ..add(color);
      stops
        ..add(at(start - _soft))
        ..add(at(start + _soft));
    }
    colors.add(colors.last);
    stops.add(1);
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: colors,
      stops: stops,
    ).createShader(const Rect.fromLTRB(0, top, _field, bottom));
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _field);

    if (showFloorShadow) {
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(100, 183), width: 95.2, height: 12),
        Paint()
          ..color = _ink.withValues(alpha: 0.16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }

    canvas
      ..save()
      ..translate(_center.dx, _center.dy)
      ..rotate(-24 * math.pi / 180)
      ..translate(-_center.dx, -_center.dy)
      ..drawCircle(_center, _radius, Paint()..shader = _bandsShader())
      ..restore();

    final ball = Rect.fromCircle(center: _center, radius: _radius);

    canvas.drawCircle(
      _center,
      _radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.32, -0.44),
          radius: 0.8,
          colors: [
            Colors.black.withValues(alpha: 0),
            Colors.black.withValues(alpha: 0.05),
            Colors.black.withValues(alpha: 0.4),
          ],
          stops: const [0, 0.6, 1],
        ).createShader(ball),
    );
    canvas.drawCircle(
      _center,
      _radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.52),
          radius: 0.48,
          colors: [
            Colors.white.withValues(alpha: 0.36),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(ball),
    );
  }

  @override
  bool shouldRepaint(_PlanetBodyPainter oldDelegate) =>
      oldDelegate.showFloorShadow != showFloorShadow;
}

class _PlanetEyesPainter extends CustomPainter {
  _PlanetEyesPainter({required this.blink, required this.look});

  final double blink;
  /// -1 … 1 — лёгкий сдвиг белков, без зрачков.
  final double look;

  static const _eyeWidth = 14.3;
  static const _eyeHeight = 35.1;
  static const _eyeCenters = [Offset(76.45, 100.05), Offset(104.95, 100.05)];
  /// Макс. сдвиг белков — спокойный, как у Grok-бота.
  static const _maxLook = 3.2;

  static double _openness(double t) {
    if (t <= 0 || t >= 1) return 1;
    final phase = (t * 4) % 1;
    final closing = (t * 4).floor().isEven;
    final eased = Curves.easeInOut.transform(phase);
    return closing ? 1 - 0.92 * eased : 0.08 + 0.92 * eased;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _field);
    final open = _openness(blink);
    final shadow = Paint()..color = _ink.withValues(alpha: 0.16);
    final white = Paint()..color = Colors.white;
    final dx = look * _maxLook;

    for (final center in _eyeCenters) {
      final c = center + Offset(dx, 0);
      final height = _eyeHeight * open;
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: c + const Offset(0, 0.5),
              width: _eyeWidth + 3,
              height: height + 3,
            ),
            const Radius.circular(8.6),
          ),
          shadow,
        )
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c, width: _eyeWidth, height: height),
            const Radius.circular(7.1),
          ),
          white,
        );
    }
  }

  @override
  bool shouldRepaint(_PlanetEyesPainter oldDelegate) =>
      oldDelegate.blink != blink || oldDelegate.look != look;
}
