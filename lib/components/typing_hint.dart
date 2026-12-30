import 'dart:async';

import 'package:flutter/material.dart';

/// Подсказка, которая «печатает» слова по очереди: набрала слово, подождала,
/// стёрла, перешла к следующему. После круга по всем словам [restBetween]
/// стоит обычная подсказка [fallback], затем круг повторяется.
///
/// На скрытой вкладке, под другим экраном и в свёрнутом приложении таймер
/// остановлен. Если в системе отключены анимации, показывается [fallback].
class TypingHint extends StatefulWidget {
  const TypingHint({
    super.key,
    required this.words,
    required this.fallback,
    required this.style,
  });

  final List<String> words;
  final String fallback;
  final TextStyle style;

  static const typeStep = Duration(milliseconds: 170);
  static const eraseStep = Duration(milliseconds: 85);
  static const holdFull = Duration(milliseconds: 1600);
  static const holdEmpty = Duration(milliseconds: 350);

  /// Пауза между кругами.
  static const restBetween = Duration(minutes: 1);

  @override
  State<TypingHint> createState() => _TypingHintState();
}

class _TypingHintState extends State<TypingHint> {
  Timer? _timer;

  /// Идёт пауза между кругами. Её таймер не зависит от видимости: иначе
  /// каждое возвращение на вкладку запускало бы новый круг раньше времени.
  Timer? _restTimer;
  bool get _resting => _restTimer != null;
  late final AppLifecycleListener _lifecycle;
  bool _appVisible = true;
  bool _tickerEnabled = true;
  bool _reduceMotion = false;

  int _word = 0;
  int _length = 0;
  bool _erasing = false;

  bool get _animated => !_reduceMotion && widget.words.isNotEmpty;

  Characters get _current =>
      widget.words[_word % widget.words.length].characters;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _appVisible = false;
        _sync();
      },
      onShow: () {
        _appVisible = true;
        _sync();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(TypingHint oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _restTimer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  /// Запускает или останавливает набор; уже идущий не сбивает.
  void _sync() {
    if (!_animated || !_tickerEnabled || !_appVisible || _resting) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer(TypingHint.holdEmpty, _step);
  }

  void _rest() {
    _timer = null;
    _restTimer = Timer(TypingHint.restBetween, () {
      setState(() => _restTimer = null);
      _sync();
    });
  }

  void _step() {
    final full = _current.length;
    late final Duration next;
    var roundDone = false;
    setState(() {
      if (_erasing) {
        _length = (_length - 1).clamp(0, full);
        if (_length == 0) {
          _erasing = false;
          _word = (_word + 1) % widget.words.length;
          roundDone = _word == 0;
          next = TypingHint.holdEmpty;
        } else {
          next = TypingHint.eraseStep;
        }
      } else {
        _length = (_length + 1).clamp(0, full);
        if (_length == full) {
          _erasing = true;
          next = TypingHint.holdFull;
        } else {
          next = TypingHint.typeStep;
        }
      }
      if (roundDone) _rest();
    });
    if (!roundDone) _timer = Timer(next, _step);
  }

  @override
  Widget build(BuildContext context) {
    // Экранному диктору — постоянная подпись, а не обрывки слов.
    return Semantics(
      label: widget.fallback,
      excludeSemantics: true,
      child: _animated && !_resting
          ? Text(
              _current.take(_length).toString(),
              style: widget.style,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
            )
          : Text(
              widget.fallback,
              style: widget.style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
    );
  }
}
