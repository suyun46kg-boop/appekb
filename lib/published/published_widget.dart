import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/services/app_stats_service.dart';
import '/services/boost_shares.dart';
import '/services/share_links.dart';
import '/theme/ekb_typography.dart';

/// Экран после подачи объявления (макет владельца «После публикации»):
/// галочка, «Ваше объявление увидят N человек» (цифра из app_stats),
/// блок «Отправьте 5 друзьям» (пока выключен — ждёт серверную награду)
/// и одна кнопка «Поделиться с друзьями».
class PublishedWidget extends StatefulWidget {
  const PublishedWidget({
    super.key,
    this.listingId,
    this.title,
    this.price,
    this.category,
  });

  final String? listingId;
  final String? title;
  final String? price;

  /// Название категории — для «пришлём уведомление всем, кто следит за …».
  final String? category;

  static String routeName = 'published';
  static String routePath = '/published';

  @override
  State<PublishedWidget> createState() => _PublishedWidgetState();
}

class _PublishedWidgetState extends State<PublishedWidget>
    with SingleTickerProviderStateMixin {
  static const _blue = Color(0xFF1A56DB);
  static const _bluePressed = Color(0xFF1341B0);
  static const _greenBg = Color(0xFFE8F7EE);
  static const _green = Color(0xFF14894A);
  static const _yellowBg = Color(0xFFFFF6D6);
  static const _yellowText = Color(0xFF3A2E00);
  static const _yellowLine = Color(0xFFF0DFA0);

  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  )..forward();

  /// Цифра «увидят … человек» из app_stats. Таблицы нет — блока нет.
  String? _reach;
  int _sent = 0;

  /// Второе нажатие, пока окно открыто, на Android закрывает первое —
  /// не даём засчитать лишнюю отправку.
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    fetchAppStats().then((stats) {
      final users = stats?.usersText.trim() ?? '';
      if (mounted && users.isNotEmpty) setState(() => _reach = users);
    });
    final id = widget.listingId;
    if (kBoostCounterLive && id != null && id.isNotEmpty) {
      BoostShares.count(id).then((n) {
        if (mounted) setState(() => _sent = n);
      });
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  void _goHome() => context.goNamed(DbddWidget.routeName);

  String _t(String ru, String ky) =>
      FFLocalizations.of(context).getVariableText(ruText: ru, kyText: ky);

  Future<void> _share(BuildContext buttonContext) async {
    final id = widget.listingId;
    if (id == null || id.isEmpty || _sharing) return;
    _sharing = true;
    HapticFeedback.lightImpact();
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    try {
      final result = await SharePlus.instance.share(
        ShareParams(
          text: ekbListingShareText(
            title: widget.title ?? '',
            price: widget.price ?? '',
            listingId: id,
          ),
          sharePositionOrigin: origin,
        ),
      );
      if (kBoostCounterLive) {
        final n = await BoostShares.record(id,
            dismissed: result.status == ShareResultStatus.dismissed);
        if (mounted) setState(() => _sent = n);
      }
    } catch (e) {
      debugPrint('Share error: $e');
    } finally {
      _sharing = false;
    }
  }

  Widget _reachBlock() => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 28),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        decoration: BoxDecoration(
          color: _blue,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.visibility_outlined,
                    color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    _t('Ваше объявление увидят', 'Жарнамаңызды көрүшөт'),
                    textAlign: TextAlign.center,
                    style: EkbTypography.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _t('$_reach человек', '$_reach адам'),
              textAlign: TextAlign.center,
              style: EkbTypography.inter(
                  fontSize: 40,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                  color: Colors.white),
            ),
          ],
        ),
      );

  Widget _boostBlock() {
    final category = (widget.category ?? '').trim();
    Widget row(IconData icon, InlineSpan text) => Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: _blue, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                text,
                style: EkbTypography.inter(
                    fontSize: 14, height: 1.4, color: _yellowText),
              ),
            ),
          ],
        );
    final bold = EkbTypography.inter(
        fontSize: 14, fontWeight: FontWeight.w800, color: _yellowText);
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _yellowBg,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Text(
            _t('Отправьте 5 друзьям — и мы:', '5 досуңузга жөнөтүңүз — биз:'),
            textAlign: TextAlign.center,
            style: EkbTypography.inter(
                fontSize: 16, fontWeight: FontWeight.w800, color: _yellowText),
          ),
          const SizedBox(height: 16),
          row(
            Icons.arrow_upward_rounded,
            TextSpan(children: [
              TextSpan(text: _t('поставим объявление ', 'жарнамаңызды ')),
              TextSpan(
                  text: _t('на первое место', 'биринчи орунга'), style: bold),
              TextSpan(text: _t('', ' коёбуз')),
            ]),
          ),
          if (category.isNotEmpty) ...[
            const SizedBox(height: 10),
            row(
              Icons.notifications_none_rounded,
              TextSpan(children: [
                TextSpan(
                    text: _t('пришлём уведомление всем, кто следит за ',
                        'көз салгандардын баарына билдирүү жиберебиз: ')),
                TextSpan(text: '«$category»', style: bold),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          const Divider(height: 1, color: _yellowLine),
          const SizedBox(height: 16),
          Row(
            children: [
              for (var n = 1; n <= kSharesForBoost; n++) ...[
                if (n > 1) const SizedBox(width: 6),
                _dot(n, n <= _sent),
              ],
              const Spacer(),
              Text(
                _t('$_sent из $kSharesForBoost',
                    '$_sent / $kSharesForBoost'),
                style: EkbTypography.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _yellowText),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dot(int n, bool done) => AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: done ? _blue : Colors.white,
          shape: BoxShape.circle,
          border: done
              ? null
              : Border.all(color: const Color(0xFFE0B84A), width: 2),
        ),
        child: done
            ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
            : Text('$n',
                style: EkbTypography.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF9A6B00))),
      );

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goHome();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Material(
                    color: const Color(0xFFF3F3F3),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: _t('Закрыть', 'Жабуу'),
                      onPressed: _goHome,
                      icon: const Icon(Icons.close_rounded,
                          color: EkbTypography.textPrimary),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ScaleTransition(
                          scale: CurvedAnimation(
                            parent: _pop,
                            curve: Curves.elasticOut,
                          ),
                          child: Container(
                            width: 76,
                            height: 76,
                            decoration: const BoxDecoration(
                              color: _greenBg,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.check_rounded,
                                color: _green, size: 40),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          _t('Объявление опубликовано!',
                              'Жарнама жарыяланды!'),
                          textAlign: TextAlign.center,
                          style: EkbTypography.inter(
                            fontSize: 26,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                            color: EkbTypography.textPrimary,
                          ),
                        ),
                        if (_reach != null) _reachBlock(),
                        // Награда за 5 отправок включится вместе с
                        // серверной частью (подъём + пуш) — до этого
                        // ничего не обещаем.
                        if (kBoostCounterLive) _boostBlock(),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottom),
                child: Builder(
                  builder: (btnCtx) => SizedBox(
                    width: double.infinity,
                    height: 58,
                    child: FilledButton.icon(
                      onPressed: () => _share(btnCtx),
                      icon: const Icon(Icons.share_rounded, size: 20),
                      label: Text(
                        _t('Поделиться с друзьями', 'Досторуңуз менен бөлүшүү'),
                        style: EkbTypography.inter(
                            fontSize: 17, fontWeight: FontWeight.w700),
                      ),
                      style: ButtonStyle(
                        backgroundColor:
                            WidgetStateProperty.resolveWith((states) =>
                                states.contains(WidgetState.pressed)
                                    ? _bluePressed
                                    : _blue),
                        foregroundColor:
                            const WidgetStatePropertyAll(Colors.white),
                        elevation: const WidgetStatePropertyAll(0),
                        shape: WidgetStatePropertyAll(RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18))),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
