import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/services/share_links.dart';
import '/theme/ekb_typography.dart';

/// Экран после подачи объявления: галочка, «Поделиться» и «Готово».
/// Минимум информации — как в HTML-прототипе.
class PublishedWidget extends StatefulWidget {
  const PublishedWidget({
    super.key,
    this.listingId,
    this.title,
    this.price,
  });

  final String? listingId;
  final String? title;
  final String? price;

  static String routeName = 'published';
  static String routePath = '/published';

  @override
  State<PublishedWidget> createState() => _PublishedWidgetState();
}

class _PublishedWidgetState extends State<PublishedWidget>
    with SingleTickerProviderStateMixin {
  static const _bg = Color(0xFFF1F4FB);
  static const _green = Color(0xFF16A34A);
  static const _text2 = Color(0xFF64748B);

  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  )..forward();

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  void _goHome() => context.goNamed(DbddWidget.routeName);

  Future<void> _share(BuildContext buttonContext) async {
    final id = widget.listingId;
    if (id == null || id.isEmpty) return;
    HapticFeedback.lightImpact();
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: ekbListingShareText(
            title: widget.title ?? '',
            price: widget.price ?? '',
            listingId: id,
          ),
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      debugPrint('Share error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = FFLocalizations.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goHome();
      },
      child: Scaffold(
        backgroundColor: _bg,
        body: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + bottom),
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ScaleTransition(
                          scale: CurvedAnimation(
                            parent: _pop,
                            curve: Curves.elasticOut,
                          ),
                          child: Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              color: _green,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: _green.withValues(alpha: 0.28),
                                  blurRadius: 24,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 40,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          l10n.getVariableText(
                            ruText: 'Объявление опубликовано',
                            kyText: 'Жарыя жарыяланды',
                          ),
                          textAlign: TextAlign.center,
                          style: EkbTypography.inter(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: EkbTypography.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l10n.getVariableText(
                            ruText: 'Его уже видят в ленте.',
                            kyText: 'Аны лентада көрүп жатышат.',
                          ),
                          textAlign: TextAlign.center,
                          style: EkbTypography.inter(
                            fontSize: 14,
                            color: _text2,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (kBoostCounterLive) ...[
                  Text(
                    l10n.getVariableText(
                      ruText:
                          'Отправьте 5 людям — ваше объявление будет первым в ленте',
                      kyText:
                          '5 адамга жөнөтүңүз — жарыяңыз лентада биринчи болот',
                    ),
                    textAlign: TextAlign.center,
                    style: EkbTypography.inter(fontSize: 13, color: _text2),
                  ),
                  const SizedBox(height: 10),
                  const _FiveSteps(done: 0),
                  const SizedBox(height: 16),
                ],
                Builder(
                  builder: (btnCtx) => SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: () => _share(btnCtx),
                      icon: const Icon(Icons.ios_share_rounded, size: 20),
                      label: Text(
                        l10n.getVariableText(
                          ruText: 'Поделиться',
                          kyText: 'Бөлүшүү',
                        ),
                        style: EkbTypography.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: EkbTypography.brandBlue,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: TextButton(
                    onPressed: _goHome,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF475569),
                    ),
                    child: Text(
                      l10n.getVariableText(ruText: 'Готово', kyText: 'Даяр'),
                      style: EkbTypography.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 5 делений «отправлено людям» (включится на этапе 3).
class _FiveSteps extends StatelessWidget {
  const _FiveSteps({required this.done});

  final int done;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 5; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 36,
            height: 6,
            decoration: BoxDecoration(
              color: i < done
                  ? EkbTypography.brandBlue
                  : const Color(0xFFDCE3EE),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ],
      ],
    );
  }
}
