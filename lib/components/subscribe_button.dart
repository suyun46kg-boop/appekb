import 'package:flutter/material.dart';

import '/flutter_flow/internationalization.dart';
import '/theme/ekb_typography.dart';

/// Кнопка подписки на категорию в синей шапке. Неяркая, в тон кнопке
/// «назад», чтобы не спорить с названием; после подписки — ещё тише.
class SubscribeButton extends StatelessWidget {
  const SubscribeButton({
    super.key,
    required this.subscribed,
    required this.onTap,
  });

  final bool subscribed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = FFLocalizations.of(context);
    return Semantics(
      button: true,
      toggled: subscribed,
      child: Material(
        color: Colors.white.withValues(alpha: subscribed ? 0 : 0.15),
        shape: StadiumBorder(
          side: subscribed
              ? BorderSide(color: Colors.white.withValues(alpha: 0.25))
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Text(
              subscribed
                  ? l10n.getVariableText(
                      ruText: 'Вы подписаны', kyText: 'Жазылдыңыз')
                  : l10n.getVariableText(
                      ruText: 'Подписаться', kyText: 'Жазылуу'),
              maxLines: 1,
              style: EkbTypography.inter(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha: subscribed ? 0.8 : 1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
