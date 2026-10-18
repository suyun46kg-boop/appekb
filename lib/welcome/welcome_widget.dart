import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '/components/ekbkg_logo.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/services/category_subscriptions.dart';
import '/services/push_notification_service.dart';
import 'welcome_model.dart';

export 'welcome_model.dart';

/// First-run welcome — logo bloom → EKBKG → fly top → aurora + Start.
class WelcomeWidget extends StatefulWidget {
  const WelcomeWidget({super.key});

  static String routeName = 'welcome';
  static String routePath = '/welcome';

  @override
  State<WelcomeWidget> createState() => _WelcomeWidgetState();
}

class _WelcomeWidgetState extends State<WelcomeWidget>
    with TickerProviderStateMixin {
  late WelcomeModel _model;
  late final AnimationController _intro;
  late final AnimationController _aurora;

  static const _textPrimary = Color(0xFF1F2937);
  static const _textSecondary = Color(0xFF6B7280);
  static const _brand = Color(0xFF3D66F0);

  /// (id категории, картинка, ключ перевода названия).
  static const _interests = [
    (3, 'assets/images/categories/category_apartment.png', 'cukp48gd'),
    (2, 'assets/images/categories/category_job.png', 'me5sh2dc'),
    (14, 'assets/images/categories/category_border.png', '4lwpgqmm'),
    (1, 'assets/images/categories/category_auto.png', 'r4qsbrdp'),
    (13, 'assets/images/categories/category_entertainment.png', 'vp95t6yz'),
    (4, 'assets/images/categories/category_services.png', 'ccc9cors'),
    (9, 'assets/images/categories/category_sale_v2.png', 'pnpqtuk7'),
    (5, 'assets/images/categories/category_parttime.png', 'noun7do1'),
  ];

  /// 0 — приветствие, 1 — выбор интересов.
  int _step = 0;
  final Set<int> _picked = {};

  /// Hidden until we know notifications are off, so the button never flashes.
  bool _notificationsOff = false;
  bool _notificationStateLoaded = false;
  bool _requestingPermission = false;

  /// The system prompt was shown (allowed or not) — unlocks the final button.
  bool _notificationPromptDone = false;

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => WelcomeModel());
    _refreshNotificationState();
    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _aurora = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _intro.forward();
    });
  }

  void _goToInterests() => setState(() => _step = 1);

  Future<void> _refreshNotificationState() async {
    final granted = await PushNotificationService.isPermissionGranted();
    if (!mounted) return;
    setState(() {
      _notificationsOff = !granted;
      _notificationStateLoaded = true;
    });
  }

  Future<void> _enableNotifications() async {
    if (_requestingPermission) return;
    setState(() => _requestingPermission = true);
    await PushNotificationService.requestPermission();
    if (!mounted) return;
    setState(() {
      _requestingPermission = false;
      _notificationPromptDone = true;
    });
    await _refreshNotificationState();
  }

  Future<void> _finish({required bool save}) async {
    if (save && _picked.isNotEmpty) {
      await CategorySubscriptions.save(_picked);
    }
    await _openHome();
  }

  Future<void> _openHome() async {
    FFAppState().hasSeenWelcome = true;
    if (!mounted) return;
    context.go('/');
  }

  @override
  void dispose() {
    _intro.dispose();
    _aurora.dispose();
    _model.dispose();
    super.dispose();
  }

  /// Absolute millisecond interval → 0..1 (HTML timeline).
  double _ms(double ms, double start, double end, [Curve c = Curves.easeOut]) {
    if (ms <= start) return 0;
    if (ms >= end) return 1;
    return c.transform((ms - start) / (end - start));
  }

  Widget _langButton(String code, String label) {
    final active = FFLocalizations.of(context).languageCode == code;
    return InkWell(
      onTap: () => setAppLanguage(context, code),
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF1F2937) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: active ? Colors.white : _textPrimary,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final size = MediaQuery.sizeOf(context);
    final title = FFLocalizations.of(context).getText('wlc1title');
    final startLabel = FFLocalizations.of(context).getText('wlc1start');

    return Scaffold(
      backgroundColor: Colors.white,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(anim),
            child: child,
          ),
        ),
        child: _step == 1
            ? KeyedSubtree(
                key: const ValueKey('interests'),
                child: _interestsStep(context),
              )
            : KeyedSubtree(
                key: const ValueKey('intro'),
                child: AnimatedBuilder(
                  animation: Listenable.merge([_intro, _aurora]),
                  builder: (context, _) {
                    final t = _intro.value;
                    final ms = t * 1800;

                    final logoWrap = _ms(ms, 0, 280, Curves.easeOut);
                    final bloomMs = ms;
                    final nameIn = _ms(ms, 200, 700, Curves.easeInOutCubic);
                    final fly = _ms(ms, 750, 1400, Curves.easeInOutCubic);
                    final auroraOp = _ms(ms, 1100, 1450, Curves.easeOut);
                    final heroOp = _ms(ms, 1200, 1550, Curves.easeOutCubic);
                    final ctaOp = _ms(ms, 1350, 1700, Curves.easeOutCubic);
                    final langOp = _ms(ms, 1150, 1500, Curves.easeOut);

                    const logoBig = 72.0;
                    const logoSmall = 28.0;
                    const nameBig = 28.0;
                    const nameSmall = 17.0;
                    const gapBig = 12.0;
                    const gapSmall = 8.0;

                    final logoSize = ui.lerpDouble(logoBig, logoSmall, fly)!;
                    final nameSize = ui.lerpDouble(nameBig, nameSmall, fly)!;
                    final nameGap = ui.lerpDouble(gapBig, gapSmall, fly)!;

                    // Stable widths (no * nameIn) — avoids position jitter
                    final nameW = title.length * nameBig * 0.58;
                    final fullClusterW = logoBig + gapBig + nameW;

                    final logoOnlyLeft = (size.width - logoBig) / 2;
                    final clusterLeft = (size.width - fullClusterW) / 2;
                    final startTop = (size.height - logoBig) / 2;

                    // Logo stays centered, then gently shifts as name appears
                    final settledLeft =
                        ui.lerpDouble(logoOnlyLeft, clusterLeft, nameIn)!;
                    final brandLeft = ui.lerpDouble(settledLeft, 24, fly)!;
                    final brandTop = ui.lerpDouble(startTop, top + 16, fly)!;

                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        // Aurora
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: size.height * 0.45,
                          child: Opacity(
                            opacity: auroraOp,
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: _AuroraPainter(time: _aurora.value),
                              ),
                            ),
                          ),
                        ),

                        // Brand cluster
                        Positioned(
                          left: brandLeft,
                          top: brandTop,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Opacity(
                                opacity: logoWrap.clamp(0.0, 1.0),
                                child: Transform.scale(
                                  scale: 0.82 + 0.18 * logoWrap,
                                  child: SizedBox(
                                    width: logoSize,
                                    height: logoSize,
                                    child: CustomPaint(
                                      painter: _BloomLogoPainter(ms: bloomMs),
                                    ),
                                  ),
                                ),
                              ),
                              ClipRect(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: nameIn.clamp(0.0, 1.0),
                                  child: Padding(
                                    padding: EdgeInsets.only(left: nameGap),
                                    child: Opacity(
                                      opacity: nameIn.clamp(0.0, 1.0),
                                      child: Text(
                                        title,
                                        maxLines: 1,
                                        softWrap: false,
                                        style: GoogleFonts.inter(
                                          fontSize: nameSize,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.5,
                                          color: _textPrimary,
                                          height: 1,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Landing content
                        Positioned.fill(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              return SingleChildScrollView(
                                physics: const ClampingScrollPhysics(),
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: constraints.maxHeight,
                                  ),
                                  child: IntrinsicHeight(
                                    child: Padding(
                                      padding: EdgeInsets.fromLTRB(
                                          24, top + 12, 24, 24 + bottom),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Row(
                                            children: [
                                              const Spacer(),
                                              Opacity(
                                                opacity: langOp,
                                                child: Row(
                                                  children: [
                                                    _langButton(
                                                      'ky',
                                                      FFLocalizations.of(
                                                              context)
                                                          .getText(
                                                              'l8qpitx7' /* KG */),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    _langButton(
                                                      'ru',
                                                      FFLocalizations.of(
                                                              context)
                                                          .getText(
                                                              'qai395nv' /* RU */),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const Spacer(flex: 2),
                                          const SizedBox(height: 16),
                                          Opacity(
                                            opacity: heroOp,
                                            child: Transform.translate(
                                              offset:
                                                  Offset(0, 16 * (1 - heroOp)),
                                              child: Center(
                                                child: ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                          maxWidth: 560),
                                                  child: Column(
                                                    children: [
                                                      Text(
                                                        FFLocalizations.of(
                                                                context)
                                                            .getText(
                                                                'wlc1hero1'),
                                                        textAlign:
                                                            TextAlign.center,
                                                        style:
                                                            GoogleFonts.inter(
                                                          fontSize: 32,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          height: 1.12,
                                                          letterSpacing: -1,
                                                          color: _textPrimary,
                                                        ),
                                                      ),
                                                      _GradientText(
                                                        FFLocalizations.of(
                                                                context)
                                                            .getText(
                                                                'wlc1hero2'),
                                                        style:
                                                            GoogleFonts.inter(
                                                          fontSize: 32,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          height: 1.12,
                                                          letterSpacing: -1,
                                                        ),
                                                        progress: _aurora.value,
                                                      ),
                                                      const SizedBox(
                                                          height: 14),
                                                      Text(
                                                        FFLocalizations.of(
                                                                context)
                                                            .getText('wlc1sub'),
                                                        textAlign:
                                                            TextAlign.center,
                                                        style:
                                                            GoogleFonts.inter(
                                                          fontSize: 15,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                          height: 1.45,
                                                          color: _textSecondary,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          const Spacer(flex: 1),
                                          const SizedBox(height: 16),
                                          Opacity(
                                            opacity: ctaOp,
                                            child: Transform.translate(
                                              offset:
                                                  Offset(0, 12 * (1 - ctaOp)),
                                              child: Center(
                                                child: ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                          maxWidth: 420),
                                                  child: SizedBox(
                                                    width: double.infinity,
                                                    height: 56,
                                                    child: FilledButton(
                                                      onPressed: ctaOp > 0.5
                                                          ? _goToInterests
                                                          : null,
                                                      style: FilledButton
                                                          .styleFrom(
                                                        backgroundColor: _brand,
                                                        disabledBackgroundColor:
                                                            _brand.withValues(
                                                                alpha: 0.5),
                                                        foregroundColor:
                                                            Colors.white,
                                                        elevation: 0,
                                                        shadowColor:
                                                            Colors.transparent,
                                                        shape:
                                                            RoundedRectangleBorder(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(
                                                                      999),
                                                        ),
                                                      ),
                                                      child: Text(
                                                        startLabel,
                                                        style:
                                                            GoogleFonts.inter(
                                                          fontSize: 16,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          letterSpacing: -0.2,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          const Spacer(flex: 1),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
      ),
    );
  }

  Widget _interestChip(int index) {
    final (id, asset, nameKey) = _interests[index];
    final selected = _picked.contains(id);
    var name = FFLocalizations.of(context).getText(nameKey);
    if (name.isNotEmpty) name = name[0].toUpperCase() + name.substring(1);

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          if (!_picked.remove(id)) _picked.add(id);
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
        decoration: BoxDecoration(
          color: selected ? _textPrimary : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? _textPrimary : const Color(0xFFE5E7EB),
          ),
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: Color(0x331F2937),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0xFFF5F5F7),
                shape: BoxShape.circle,
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.asset(asset, fit: BoxFit.cover),
            ),
            const SizedBox(width: 10),
            Text(
              name,
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : _textPrimary,
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: selected
                  ? const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Icon(Icons.check_rounded,
                          size: 18, color: Colors.white),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _interestsStep(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final size = MediaQuery.sizeOf(context);
    final l10n = FFLocalizations.of(context);
    final count = _picked.length;
    final continueLabel =
        l10n.getVariableText(ruText: 'Продолжить', kyText: 'Улантуу');

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: size.height * 0.45,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _aurora,
              builder: (context, _) => CustomPaint(
                painter: _AuroraPainter(time: _aurora.value),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(24, top + 16, 24, 24 + bottom),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _stepDot(false),
                      const SizedBox(width: 6),
                      _stepDot(true),
                      const Spacer(),
                      TextButton(
                        onPressed: () => _finish(save: false),
                        style: TextButton.styleFrom(
                          foregroundColor: _textSecondary,
                        ),
                        child: Text(
                          l10n.getVariableText(
                            ruText: 'Пропустить',
                            kyText: 'Өткөрүп жиберүү',
                          ),
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Text(
                    l10n.getVariableText(
                      ruText: 'Что вам интересно?',
                      kyText: 'Сизди эмне кызыктырат?',
                    ),
                    style: GoogleFonts.inter(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      height: 1.12,
                      letterSpacing: -1,
                      color: _textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.getVariableText(
                      ruText:
                          'Пришлём уведомление, когда появятся новые объявления',
                      kyText: 'Жаңы жарыялар чыкканда билдирме жөнөтөбүз',
                    ),
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      height: 1.45,
                      color: _textSecondary,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (var i = 0; i < _interests.length; i++)
                            _interestChip(i),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_notificationsOff && !_notificationPromptDone) ...[
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: FilledButton.icon(
                            onPressed: count == 0 || _requestingPermission
                                ? null
                                : _enableNotifications,
                            icon: const Icon(
                              Icons.notifications_active_rounded,
                              size: 22,
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: _brand,
                              disabledBackgroundColor:
                                  _brand.withValues(alpha: 0.35),
                              foregroundColor: Colors.white,
                              disabledForegroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            label: Text(
                              l10n.getVariableText(
                                ruText: 'Включить уведомления',
                                kyText: 'Билдирмелерди күйгүзүү',
                              ),
                              style: GoogleFonts.inter(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: FilledButton(
                          onPressed: count > 0 &&
                                  _notificationStateLoaded &&
                                  !(_notificationsOff &&
                                      !_notificationPromptDone)
                              ? () => _finish(save: true)
                              : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: _brand,
                            disabledBackgroundColor:
                                _brand.withValues(alpha: 0.35),
                            foregroundColor: Colors.white,
                            disabledForegroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          child: Text(
                            count > 0
                                ? '$continueLabel · $count'
                                : l10n.getVariableText(
                                    ruText: 'Выберите категории',
                                    kyText: 'Категорияларды тандаңыз',
                                  ),
                            style: GoogleFonts.inter(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _stepDot(bool active) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      width: active ? 22 : 8,
      height: 8,
      decoration: BoxDecoration(
        color: active ? _brand : const Color(0xFFE5E7EB),
        borderRadius: BorderRadius.circular(999),
      ),
    );
  }
}

class _GradientText extends StatelessWidget {
  const _GradientText(this.text, {required this.style, required this.progress});

  final String text;
  final TextStyle style;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final shift = (math.sin(progress * math.pi * 2) + 1) / 2;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) {
        return LinearGradient(
          begin: Alignment(-1 + shift * 0.5, 0),
          end: Alignment(1 + shift * 0.3, 0),
          colors: const [
            Color(0xFF1A56DB),
            Color(0xFF3D66F0),
            Color(0xFF5B8DEF),
            Color(0xFF93B4F8),
          ],
        ).createShader(bounds);
      },
      child: Text(text, textAlign: TextAlign.center, style: style),
    );
  }
}

/// Yellow sunflower bloom — matches HTML: core then petals scale from center.
class _BloomLogoPainter extends CustomPainter {
  _BloomLogoPainter({required this.ms});

  final double ms;

  /// cubic-bezier(.34, 1.4, .64, 1) ≈ HTML core curve
  static const _coreCurve = Cubic(0.34, 1.4, 0.64, 1.0);
  static const _petalCurve = Cubic(0.16, 1.0, 0.3, 1.0);

  static final _petal = Path()
    ..moveTo(0, -15)
    ..cubicTo(7.6, -9.8, 7.6, 9.8, 0, 15)
    ..cubicTo(-7.6, 9.8, -7.6, -9.8, 0, -15)
    ..close();

  double _seg(double start, double dur, Curve curve) {
    if (ms <= start) return 0;
    if (ms >= start + dur) return 1;
    return curve.transform((ms - start) / dur);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 120.0;
    canvas.scale(s);
    final paint = Paint()..style = PaintingStyle.fill;

    // Core — HTML: scale 0.35→1, opacity 0→1, delay 50ms, dur 400ms
    final coreT = _seg(50, 400, _coreCurve);
    if (coreT > 0) {
      canvas.save();
      canvas.translate(60, 60);
      canvas.scale(0.35 + 0.65 * coreT);
      paint.color =
          EkbkgLogo.brandYellow.withValues(alpha: coreT.clamp(0.0, 1.0));
      canvas.drawCircle(Offset.zero, 18, paint);
      canvas.restore();
    }

    // Petals — HTML: scale 0.2→1, delays 100 + i*40ms, dur 400ms
    for (var i = 0; i < 12; i++) {
      final petalT = _seg(100.0 + i * 40.0, 400, _petalCurve);
      if (petalT <= 0) continue;

      final angle = i * math.pi / 6;
      canvas.save();
      canvas.translate(60, 60);
      canvas.rotate(angle);
      canvas.translate(0, -37);
      // Scale from petal center (path is centered on origin) — like fill-box
      canvas.scale(0.2 + 0.8 * petalT);
      paint.color =
          EkbkgLogo.brandYellow.withValues(alpha: petalT.clamp(0.0, 1.0));
      canvas.drawPath(_petal, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _BloomLogoPainter oldDelegate) =>
      oldDelegate.ms != ms;
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter({required this.time});

  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time * math.pi * 2;
    // Soft single-hue brand wash — no loud multi-color blobs
    final breathe = 0.92 + 0.08 * math.sin(t);

    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(size.width * 0.5, size.height * 0.15),
        Offset(size.width * 0.5, size.height),
        [
          const Color(0x001A56DB),
          Color.fromRGBO(61, 102, 240, 0.10 * breathe),
          Color.fromRGBO(26, 86, 219, 0.18 * breathe),
        ],
        const [0.0, 0.45, 1.0],
      );
    canvas.drawRect(rect, paint);

    // One very soft highlight, same blue family
    canvas.drawCircle(
      Offset(
        size.width * (0.5 + 0.04 * math.sin(t * 0.6)),
        size.height * 0.85,
      ),
      size.width * 0.55,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 56)
        ..color = Color.fromRGBO(147, 180, 248, 0.22 * breathe),
    );
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter oldDelegate) =>
      oldDelegate.time != time;
}
