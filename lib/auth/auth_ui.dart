import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '/components/ekbkg_logo.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/theme/ekb_breakpoints.dart';
import '/theme/ekb_form_ui.dart';

export '/theme/ekb_form_ui.dart';

/// Page frame: back button row, scrollable content, footer pinned to the
/// bottom (it rides up with the keyboard).
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.onBack,
    required this.child,
    required this.footer,
    this.trailing,
  });

  final VoidCallback onBack;
  final Widget child;
  final Widget footer;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: GestureDetector(
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: Scaffold(
          backgroundColor: EkbFormColors.bg,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: EkbBreakpoints.maxAuthWidth,
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 24, 0),
                      child: Row(
                        children: [
                          EkbBackButton(onTap: onBack),
                          const Spacer(),
                          if (trailing != null) trailing!,
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                        child: child,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                      child: footer,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Logo, large title and one line of explanation.
class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key, required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const EkbkgLogo(size: 44),
        const SizedBox(height: 20),
        Text(
          title,
          style: ekbText(
            32,
            weight: FontWeight.w700,
            height: 1.15,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: ekbText(16, color: EkbFormColors.text2, height: 1.4),
        ),
      ],
    );
  }
}

/// "Нет аккаунта? Создать аккаунт" row with a full-size tap target.
class AuthSwitchLink extends StatelessWidget {
  const AuthSwitchLink({
    super.key,
    required this.question,
    required this.action,
    required this.onTap,
  });

  final String question;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Wrap, not Row: long translations or large system text move the
    // action onto its own line instead of overflowing.
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          question,
          textAlign: TextAlign.center,
          style: ekbText(15, color: EkbFormColors.text2),
        ),
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: EkbFormColors.accent,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: const Size(44, 44),
          ),
          child: Text(
            action,
            style: ekbText(
              15,
              weight: FontWeight.w600,
              color: EkbFormColors.accent,
            ),
          ),
        ),
      ],
    );
  }
}

/// Two-segment progress indicator for multi-step forms.
class AuthStepProgress extends StatelessWidget {
  const AuthStepProgress({super.key, required this.step, required this.count});

  final int step;
  final int count;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 22.0 * count + 6 * (count - 1),
      child: Row(
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                height: 5,
                decoration: BoxDecoration(
                  color: i <= step
                      ? EkbFormColors.accent
                      : EkbFormColors.disabledFill,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Replaces the current auth screen with [routeName] using a soft fade, so
/// login <-> sign-up feels like one flow and doesn't grow the back stack.
void authSwapTo(BuildContext context, String routeName) {
  context.pushReplacementNamed(
    routeName,
    extra: <String, dynamic>{
      kTransitionInfoKey: const TransitionInfo(
        hasTransition: true,
        transitionType: PageTransitionType.fade,
        duration: Duration(milliseconds: 220),
      ),
    },
  );
}
