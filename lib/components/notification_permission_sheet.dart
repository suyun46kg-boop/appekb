import 'package:flutter/material.dart';

import '/flutter_flow/flutter_flow_theme.dart';
import '/flutter_flow/internationalization.dart';

/// Pre-permission sheet shown before the system notification prompt.
/// Pops `true` when the user wants notifications, `false` otherwise.
class NotificationPermissionSheet extends StatelessWidget {
  const NotificationPermissionSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = FlutterFlowTheme.of(context);
    final l10n = FFLocalizations.of(context);

    return Container(
      decoration: BoxDecoration(
        color: theme.secondaryBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        12,
        24,
        16 + MediaQuery.of(context).padding.bottom,
      ),
      // Альбомная ориентация / крупный шрифт: кнопка «Позже» уезжала за край.
      child: SingleChildScrollView(
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: theme.secondaryText.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 24),
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: theme.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.notifications_active_rounded,
              color: theme.primary,
              size: 28,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.getVariableText(
              ruText: 'Включить уведомления?',
              kyText: 'Билдирмелерди күйгүзөсүзбү?',
            ),
            textAlign: TextAlign.center,
            style: theme.titleLarge.override(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.getVariableText(
              ruText: 'Сообщим, когда появятся новые объявления.',
              kyText: 'Жаңы жарыялар чыкканда кабарлайбыз.',
            ),
            textAlign: TextAlign.center,
            style: theme.bodyMedium.override(color: theme.secondaryText),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: theme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: theme.titleSmall.override(
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(l10n.getVariableText(
                ruText: 'Включить',
                kyText: 'Күйгүзүү',
              )),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: TextButton(
              onPressed: () => Navigator.pop(context, false),
              style: TextButton.styleFrom(
                foregroundColor: theme.secondaryText,
              ),
              child: Text(l10n.getVariableText(
                ruText: 'Позже',
                kyText: 'Кийинчерээк',
              )),
            ),
          ),
        ],
        ),
      ),
    );
  }
}
