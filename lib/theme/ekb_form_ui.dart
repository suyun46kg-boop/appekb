import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '/flutter_flow/flutter_flow_util.dart';

/// Form design language shared by auth and "create listing" screens
/// (iOS-style: white page, filled fields without borders, pinned button).
class EkbFormColors {
  EkbFormColors._();

  // Deep indigo palette: one action colour, cool slate neutrals.
  static const bg = Colors.white;
  static const fill = Color(0xFFF3F5F9);
  // Buttons, focus rings, links, progress (~8:1 with white text).
  static const accent = Color(0xFF2F3FBF);
  static const text = Color(0xFF0F172A);
  // Secondary text: ~4.8:1 on white.
  static const text2 = Color(0xFF64748B);
  static const red = Color(0xFFD9423A);
  static const disabledFill = Color(0xFFE8EBF2);
  static const disabledText = Color(0xFF8A93A6);
  static const divider = Color(0xFFE8EBF2);
}

/// SF Pro on iOS (feels native there), Inter everywhere else.
TextStyle ekbText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color color = EkbFormColors.text,
  double? height,
  double? letterSpacing,
}) {
  final base = TextStyle(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
  );
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    return base.copyWith(
      fontFamily: size >= 20 ? 'CupertinoSystemDisplay' : 'CupertinoSystemText',
    );
  }
  return GoogleFonts.inter(
    textStyle: base.copyWith(letterSpacing: letterSpacing),
  );
}

/// Round grey back button with a 44pt+ tap target.
class EkbBackButton extends StatelessWidget {
  const EkbBackButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: MaterialLocalizations.of(context).backButtonTooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: EkbFormColors.fill,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: EkbFormColors.text,
          ),
        ),
      ),
    );
  }
}

/// Grey rounded box with the same focus/error treatment as [EkbTextField];
/// used for the field itself and for tappable pickers.
BoxDecoration ekbFieldDecoration({
  required bool focused,
  required bool hasError,
}) {
  final accent = hasError ? EkbFormColors.red : EkbFormColors.accent;
  return BoxDecoration(
    color: focused ? Colors.white : EkbFormColors.fill,
    borderRadius: BorderRadius.circular(14),
    border: Border.all(
      color: hasError || focused ? accent : Colors.transparent,
      width: 1.5,
    ),
    boxShadow: [
      if (focused)
        BoxShadow(color: accent.withValues(alpha: 0.12), spreadRadius: 4),
    ],
  );
}

/// Helper / error line under a field.
class EkbFieldMessage extends StatelessWidget {
  const EkbFieldMessage({super.key, this.error, this.helper});

  final String? error;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    final message = error ?? helper;
    final hasError = error != null;
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      alignment: Alignment.topLeft,
      child: message == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasError) ...[
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.error_rounded,
                        size: 15,
                        color: EkbFormColors.red,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      message,
                      style: ekbText(
                        13,
                        color:
                            hasError ? EkbFormColors.red : EkbFormColors.text2,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Mixin for anything that can be shaken to point at invalid input.
mixin EkbShakeable<T extends StatefulWidget>
    on State<T>, SingleTickerProviderStateMixin<T> {
  late final AnimationController shakeController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  /// Shake + haptic tap; subclasses may also move focus.
  void shake() {
    HapticFeedback.mediumImpact();
    shakeController.forward(from: 0);
  }

  Widget buildShaking(Widget child) {
    return AnimatedBuilder(
      animation: shakeController,
      builder: (context, child) {
        final t = shakeController.value;
        final dx = math.sin(t * math.pi * 6) * 8 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: child,
    );
  }

  @override
  void dispose() {
    shakeController.dispose();
    super.dispose();
  }
}

/// Filled text field with a floating label, focus ring, inline error and
/// a shake animation ([EkbTextFieldState.shake]) for invalid input.
class EkbTextField extends StatefulWidget {
  const EkbTextField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.label,
    this.errorText,
    this.helperText,
    this.prefixText,
    this.suffixText,
    this.keyboardType,
    this.textInputAction,
    this.onSubmitted,
    this.onChanged,
    this.inputFormatters,
    this.autofillHints,
    this.textCapitalization = TextCapitalization.none,
    this.obscurable = false,
    this.minLines,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String label;
  final String? errorText;
  final String? helperText;
  final String? prefixText;
  final String? suffixText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? inputFormatters;
  final Iterable<String>? autofillHints;
  final TextCapitalization textCapitalization;
  final bool obscurable;
  final int? minLines;
  final int? maxLines;

  @override
  State<EkbTextField> createState() => EkbTextFieldState();
}

class EkbTextFieldState extends State<EkbTextField>
    with SingleTickerProviderStateMixin, EkbShakeable {
  bool _obscured = true;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(EkbTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onFocus);
      widget.focusNode.addListener(_onFocus);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocus);
    super.dispose();
  }

  void _onFocus() => setState(() {});

  @override
  void shake() {
    super.shake();
    widget.focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final focused = widget.focusNode.hasFocus;
    final hasError = widget.errorText != null;
    final multiline = widget.maxLines != 1;

    final field = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      decoration: ekbFieldDecoration(focused: focused, hasError: hasError),
      child: TextField(
        controller: widget.controller,
        focusNode: widget.focusNode,
        keyboardType:
            widget.keyboardType ?? (multiline ? TextInputType.multiline : null),
        textInputAction: widget.textInputAction,
        onSubmitted: widget.onSubmitted,
        onChanged: widget.onChanged,
        inputFormatters: widget.inputFormatters,
        autofillHints: widget.autofillHints,
        textCapitalization: widget.textCapitalization,
        obscureText: widget.obscurable && _obscured,
        enableSuggestions: !widget.obscurable,
        autocorrect: !widget.obscurable,
        minLines: widget.minLines,
        maxLines: widget.obscurable ? 1 : widget.maxLines,
        cursorColor: EkbFormColors.accent,
        style: ekbText(17, height: multiline ? 1.4 : null),
        decoration: InputDecoration(
          labelText: widget.label,
          alignLabelWithHint: multiline,
          labelStyle: ekbText(16, color: EkbFormColors.text2),
          floatingLabelStyle: ekbText(
            13,
            weight: FontWeight.w500,
            color: hasError
                ? EkbFormColors.red
                : (focused ? EkbFormColors.accent : EkbFormColors.text2),
          ),
          prefixText: widget.prefixText,
          prefixStyle: ekbText(17, weight: FontWeight.w500),
          suffixText: widget.suffixText,
          suffixStyle: ekbText(17, color: EkbFormColors.text2),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          suffixIcon: widget.obscurable
              ? IconButton(
                  onPressed: () => setState(() => _obscured = !_obscured),
                  tooltip: FFLocalizations.of(context)
                      .getText(_obscured ? 'authpwdshow' : 'authpwdhide'),
                  icon: Icon(
                    _obscured
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: EkbFormColors.text2,
                    size: 22,
                  ),
                )
              : null,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        buildShaking(field),
        EkbFieldMessage(error: widget.errorText, helper: widget.helperText),
      ],
    );
  }
}

/// Main action button. While the form is incomplete it stays tappable
/// (to point at what is missing) but is drawn muted.
class EkbPrimaryButton extends StatefulWidget {
  const EkbPrimaryButton({
    super.key,
    required this.label,
    required this.ready,
    required this.loading,
    required this.onTap,
  });

  final String label;
  final bool ready;
  final bool loading;
  final VoidCallback onTap;

  @override
  State<EkbPrimaryButton> createState() => _EkbPrimaryButtonState();
}

class _EkbPrimaryButtonState extends State<EkbPrimaryButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final ready = widget.ready || widget.loading;
    final foreground = ready ? Colors.white : EkbFormColors.disabledText;

    return Semantics(
      button: true,
      enabled: !widget.loading,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: widget.loading
            ? null
            : () {
                HapticFeedback.selectionClick();
                widget.onTap();
              },
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ready ? EkbFormColors.accent : EkbFormColors.disabledFill,
              borderRadius: BorderRadius.circular(16),
            ),
            child: widget.loading
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      valueColor: AlwaysStoppedAnimation(foreground),
                    ),
                  )
                : Text(
                    widget.label,
                    style: ekbText(
                      17,
                      weight: FontWeight.w600,
                      color: foreground,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
