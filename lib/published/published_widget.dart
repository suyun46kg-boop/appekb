import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/services/analytics_service.dart';
import '/services/app_stats_service.dart';
import '/services/auto_ad_offer.dart';
import '/services/boost_progress.dart';
import '/services/share_links.dart';
import '/theme/ekb_typography.dart';

/// Экран после подачи объявления (макет владельца «После публикации»):
/// галочка, «Ваше объявление увидят N человек» (цифра из app_stats),
/// блок «Отправьте 5 друзьям» (прогресс с сервера, включается в админке)
/// и одна кнопка «Поделиться с друзьями».
/// Для продажи машины вместо этих блоков — скидка у автоблогера.
class PublishedWidget extends StatefulWidget {
  const PublishedWidget({
    super.key,
    this.listingId,
    this.title,
    this.price,
    this.category,
    this.categoryId,
  });

  final String? listingId;
  final String? title;
  final String? price;

  /// Название категории — для «пришлём уведомление всем, кто следит за …».
  final String? category;

  /// id категории или подкатегории — решает, показывать ли скидку автоблогера.
  final int? categoryId;

  static String routeName = 'published';
  static String routePath = '/published';

  @override
  State<PublishedWidget> createState() => _PublishedWidgetState();
}

class _PublishedWidgetState extends State<PublishedWidget>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _blue = Color(0xFF1A56DB);
  static const _bluePressed = Color(0xFF1341B0);
  static const _tint = Color(0xFFEDF2FD);
  static const _tintPressed = Color(0xFFDCE6FB);
  static const _muted = Color(0xFF5B6070);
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

  /// null — блок «Отправьте 5 друзьям» не показываем (выключен в админке).
  BoostProgress? _boost;

  /// Второе нажатие, пока окно открыто, на Android закрывает первое.
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    fetchAppStats().then((stats) {
      final users = stats?.usersText.trim() ?? '';
      if (mounted && users.isNotEmpty) setState(() => _reach = users);
    });
    _loadBoost();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final waiter = _resumed;
    if (waiter != null && !waiter.isCompleted) waiter.complete();
    _pop.dispose();
    super.dispose();
  }

  /// Ждёт возвращения из мессенджера после «Поделиться».
  Completer<void>? _resumed;

  /// Друзья открывают ссылку, пока автор в мессенджере, — обновляем
  /// прогресс, когда он возвращается в приложение.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final waiter = _resumed;
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete();
    } else {
      _loadBoost();
    }
  }

  /// От нажатия «Поделиться» до возвращения в приложение. Android отдаёт
  /// результат share_plus только после возвращения (ещё до resumed), iOS —
  /// когда закрылось окно мессенджера поверх нас.
  Future<Duration> _timeAway(DateTime opened) async {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      final waiter = _resumed = Completer<void>();
      await waiter.future;
      _resumed = null;
    }
    return DateTime.now().difference(opened);
  }

  Future<void> _loadBoost() async {
    final id = widget.listingId;
    if (id == null || id.isEmpty) return;
    final progress = await fetchBoostProgress(id);
    if (mounted) setState(() => _boost = progress);
  }

  bool get _autoOffer => showsAutoAdOffer(widget.categoryId);

  Future<void> _openAutoAd() async {
    HapticFeedback.lightImpact();
    var opened = false;
    try {
      opened = await launchUrl(
        autoAdWhatsAppUri(widget.title),
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('Auto ad WhatsApp open error: $e');
    }
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            _t('Не удалось открыть WhatsApp', 'WhatsApp ачылган жок')),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _goHome() => context.goNamed(DbddWidget.routeName);

  String _t(String ru, String ky) =>
      FFLocalizations.of(context).getVariableText(ruText: ru, kyText: ky);

  Future<void> _share(BuildContext buttonContext) async {
    final id = widget.listingId;
    if (id == null || id.isEmpty || _sharing) return;
    _sharing = true;
    AnalyticsService.track('share_tap', {
      'listing_id': id,
      'source': 'published',
    });
    HapticFeedback.lightImpact();
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    try {
      final opened = DateTime.now();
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
      final counts =
          _boost != null && shareTargetCounts(result.status, result.raw);
      debugPrint('boost share: ${result.status.name} "${result.raw}" '
          'block=${_boost != null} counts=$counts');
      if (counts) {
        final away = await _timeAway(opened);
        if (!mounted) return;
        debugPrint('boost share: away ${away.inMilliseconds} ms');
        if (away >= kMinShareAway) await recordShareTap(id, result.raw);
      }
      await _loadBoost();
    } catch (e) {
      debugPrint('Share error: $e');
    } finally {
      _sharing = false;
    }
  }

  /// Скидка 50% на рекламу у автоблогера: кнопка сразу открывает WhatsApp.
  Widget _autoOfferBlock() => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 18),
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        decoration: BoxDecoration(
          color: _tint,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 132,
                  height: 132,
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                      color: _blue, shape: BoxShape.circle),
                  child: ClipOval(
                    child: Image.asset(kAutoAdPhoto,
                        fit: BoxFit.cover, excludeFromSemantics: true),
                  ),
                ),
                Positioned(
                  right: -34,
                  bottom: 2,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _blue,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _tint, width: 4),
                    ),
                    child: Text(
                      '−50%',
                      style: EkbTypography.inter(
                          fontSize: 25,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                          color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              kAutoAdBloggerName,
              style: EkbTypography.inter(
                  fontSize: 15, fontWeight: FontWeight.w600, color: _muted),
            ),
            const SizedBox(height: 10),
            Text(
              _t('Продайте машину быстрее! Скидка 50% на рекламу у автоблогера',
                  'Машинаңызды тезирээк сатыңыз! Автоблогердин рекламасына '
                      '50% скидка'),
              textAlign: TextAlign.center,
              style: EkbTypography.inter(
                  fontSize: 21,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                  color: EkbTypography.textPrimary),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                onPressed: _openAutoAd,
                style: _buttonStyle(_blue, _bluePressed, Colors.white),
                child: Text(
                  _t('Получить скидку', 'Скидка алуу'),
                  style: EkbTypography.inter(
                      fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      );

  ButtonStyle _buttonStyle(Color color, Color pressed, Color foreground) =>
      ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.pressed) ? pressed : color),
        foregroundColor: WidgetStatePropertyAll(foreground),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
      );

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

  /// Подписки хранятся по корневым разделам, а форма передаёт
  /// «Раздел · Подраздел».
  String get _rootCategory =>
      (widget.category ?? '').split(' · ').first.trim();

  Widget _boostBlock(BoostProgress boost) {
    final category = _rootCategory;
    final needed = boost.needed;
    final sent = boost.shares;
    // Одна отправка в мессенджер — это рассылка нескольким друзьям сразу,
    // поэтому при needed = 1 просим «5 друзьям» и не рисуем один кружок.
    final single = needed == 1;
    final friends = single ? 5 : needed;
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
            _t('Отправьте $friends друзьям — и мы:',
                '$friends досуңузга жөнөтүңүз — биз:'),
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
              TextSpan(
                children: _t('ru', 'ky') == 'ru'
                    ? [
                        const TextSpan(
                            text: 'отправим ваше объявление уведомлением '
                                'всем, кто ищет '),
                        TextSpan(text: '«$category»', style: bold),
                      ]
                    : [
                        TextSpan(text: '«$category»', style: bold),
                        const TextSpan(
                            text: ' издеп жаткандарга жарнамаңызды '
                                'уведомление кылып жөнөтөбүз'),
                      ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          const Divider(height: 1, color: _yellowLine),
          const SizedBox(height: 16),
          if (!single) ...[
            Row(
              children: [
                // Больше 6 кружков не влезает в узкий экран — тогда только счёт.
                if (needed <= 6)
                  for (var n = 1; n <= needed; n++) ...[
                    if (n > 1) const SizedBox(width: 6),
                    _dot(n, n <= sent),
                  ],
                const Spacer(),
                Text(
                  _t('$sent из $needed', '$sent / $needed'),
                  style: EkbTypography.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _yellowText),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Text(
            boost.boostedAt != null
                ? _t('Объявление уже поднято — спасибо друзьям!',
                    'Жарнама көтөрүлдү — досторуңузга рахмат!')
                : single
                    ? _t('Нажмите «Поделиться» и отправьте ссылку друзьям '
                            'в мессенджере',
                        '«Бөлүшүү» баскычын басып, шилтемени мессенжерде '
                            'досторуңузга жөнөтүңүз')
                    : _t('Отправьте ссылку другу в мессенджере — засчитаем',
                        'Шилтемени мессенжерде досуңузга жөнөтүңүз — эсептейбиз'),
            textAlign: TextAlign.center,
            style: EkbTypography.inter(
                fontSize: 13,
                fontWeight: boost.boostedAt != null
                    ? FontWeight.w700
                    : FontWeight.w400,
                color: boost.boostedAt != null ? _green : _yellowText),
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
                            width: _autoOffer ? 52 : 76,
                            height: _autoOffer ? 52 : 76,
                            decoration: BoxDecoration(
                              color: _autoOffer ? _tint : _greenBg,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.check_rounded,
                                color: _autoOffer ? _blue : _green,
                                size: _autoOffer ? 28 : 40),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          _t('Объявление опубликовано!',
                              'Жарнама жарыяланды!'),
                          textAlign: TextAlign.center,
                          style: EkbTypography.inter(
                            fontSize: _autoOffer ? 23 : 26,
                            height: 1.2,
                            fontWeight: FontWeight.w800,
                            color: EkbTypography.textPrimary,
                          ),
                        ),
                        if (_autoOffer) ...[
                          if ((widget.title ?? '').trim().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              widget.title!.trim(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: EkbTypography.inter(
                                  fontSize: 15, color: _muted),
                            ),
                          ],
                          _autoOfferBlock(),
                        ] else ...[
                          if (_reach != null) _reachBlock(),
                          if (_boost != null) _boostBlock(_boost!),
                        ],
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
                      style: _autoOffer
                          ? _buttonStyle(_tint, _tintPressed, _bluePressed)
                          : _buttonStyle(_blue, _bluePressed, Colors.white),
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
