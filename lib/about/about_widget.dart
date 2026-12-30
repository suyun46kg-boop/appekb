import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/services/analytics_service.dart';
import '/services/app_stats_service.dart';
import '/services/share_links.dart';
import '/theme/ekb_breakpoints.dart';
import '/theme/ekb_typography.dart';

/// Профиль → «О нас»: что такое ЭКБ Кейжи, цифры, ссылки, версия.
///
/// Цифры из `app_stats`. Таблицы нет или запрос не удался — блок с цифрами
/// скрыт, остальной экран работает. Базу этот экран не меняет.
class AboutWidget extends StatefulWidget {
  const AboutWidget({super.key});

  static String routeName = 'about';
  static String routePath = '/about';

  @override
  State<AboutWidget> createState() => _AboutWidgetState();
}

class _AboutWidgetState extends State<AboutWidget> {
  static const _bg = Color(0xFFF1F4FB);
  static const _blue = Color(0xFF1A56DB);
  static const _bluePressed = Color(0xFF1341B0);
  static const _text = Color(0xFF0F172A);
  static const _text2 = Color(0xFF64748B);
  static const _border = Color(0xFFE2E8F0);
  static const _pageHPad = 20.0;

  static final _supportUri = Uri.parse('https://wa.me/79964942099');
  static final _instagramUri =
      Uri.parse('https://www.instagram.com/ekbkg.official/');

  late final Future<AppStats?> _statsFuture = fetchAppStats();
  late final Future<PackageInfo> _packageFuture = PackageInfo.fromPlatform();

  void _goBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.goNamed(ProfileWidget.routeName);
    }
  }

  Future<void> _inviteFriend(BuildContext buttonContext) async {
    AnalyticsService.track('share_tap', {'source': 'about'});
    HapticFeedback.lightImpact();
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: ekbInviteText(FFLocalizations.of(context).languageCode),
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      debugPrint('About invite share error: $e');
    }
  }

  Future<void> _openSupport() async {
    var opened = false;
    try {
      opened = await launchUrl(
        _supportUri,
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('About support open error: $e');
    }
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(FFLocalizations.of(context).getText('supporterr')),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _openInstagram() async {
    var opened = false;
    try {
      opened = await launchUrl(
        _instagramUri,
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('About Instagram open error: $e');
    }
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          FFLocalizations.of(context).getVariableText(
            ruText: 'Не удалось открыть Instagram',
            kyText: 'Instagram ачылган жок',
          ),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _header(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final l10n = FFLocalizations.of(context);
    return Container(
      width: double.infinity,
      color: _blue,
      padding: EdgeInsets.fromLTRB(_pageHPad, topPad + 8, _pageHPad, 28),
      child: Center(
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: EkbBreakpoints.maxHeaderWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                onPressed: _goBack,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.getVariableText(
                  ruText: 'ЭКБ Кейжи',
                  kyText: 'ЭКБ Кейжи',
                ),
                style: EkbTypography.inter(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.getVariableText(
                  ruText: 'Объявления кыргызов Екатеринбурга',
                  kyText: 'Екатеринбургдагы кыргыздардын жарнамалары',
                ),
                style: EkbTypography.inter(
                  fontSize: 14,
                  color: Colors.white.withValues(alpha: 0.88),
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statCell({
    required String value,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: _blue,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EkbTypography.inter(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: EkbTypography.inter(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.85),
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statsBlock(AppStats stats, FFLocalizations l10n) {
    final items = <({String value, String label})>[
      if (stats.usersText.isNotEmpty)
        (
          value: stats.usersText,
          label: l10n.getVariableText(ruText: 'Скачали приложение', kyText: 'Жүктөп алышты'),
        ),
      if (stats.listingsText.isNotEmpty)
        (
          value: stats.listingsText,
          label: l10n.getVariableText(
            ruText: 'Объявлений',
            kyText: 'Жарнамалар',
          ),
        ),
      if (stats.newWeekText.isNotEmpty)
        (
          value: stats.newWeekText,
          label: l10n.getVariableText(
            ruText: 'Новых за неделю',
            kyText: 'Жумадагы жаңылар',
          ),
        ),
      if (stats.viewsWeekText.isNotEmpty)
        (
          value: stats.viewsWeekText,
          label: l10n.getVariableText(
            ruText: 'Просмотров за неделю',
            kyText: 'Жумадагы көрүүлөр',
          ),
        ),
    ];
    if (items.isEmpty) return const SizedBox.shrink();

    // Строки по две плитки: высота подстраивается под текст (сетка с
    // фиксированным соотношением переполнялась на узком экране и при
    // крупном шрифте).
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 10));
      rows.add(IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
                child: _statCell(
                    value: items[i].value, label: items[i].label)),
            const SizedBox(width: 10),
            Expanded(
              child: i + 1 < items.length
                  ? _statCell(
                      value: items[i + 1].value, label: items[i + 1].label)
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ));
    }
    return Column(children: rows);
  }

  Widget _linkTile({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool showDivider = true,
  }) {
    return Column(
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            overlayColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.pressed)) {
                return _bluePressed.withValues(alpha: 0.08);
              }
              return null;
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: iconColor, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: EkbTypography.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: _text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: EkbTypography.inter(
                            fontSize: 12,
                            color: _text2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Color(0xFF94A3B8),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (showDivider)
          const Divider(height: 1, indent: 72, color: _border),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = FFLocalizations.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: _bg,
      body: Column(
        children: [
          _header(context),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                _pageHPad,
                20,
                _pageHPad,
                24 + bottom,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: EkbBreakpoints.maxFormWidth,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FutureBuilder<AppStats?>(
                        future: _statsFuture,
                        builder: (context, snap) {
                          final stats = snap.data;
                          if (stats == null) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: _statsBlock(stats, l10n),
                          );
                        },
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: _border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            Builder(
                              builder: (btnCtx) => _linkTile(
                                icon: Icons.person_add_alt_1_rounded,
                                iconColor: const Color(0xFF15803D),
                                iconBg: const Color(0xFFECFDF3),
                                title: l10n.getVariableText(
                                  ruText: 'Пригласить друга',
                                  kyText: 'Досуңду чакыр',
                                ),
                                subtitle: l10n.getVariableText(
                                  ruText: 'Поделиться ссылкой на приложение',
                                  kyText: 'Тиркеменин шилтемесин бөлүшүү',
                                ),
                                onTap: () => _inviteFriend(btnCtx),
                              ),
                            ),
                            _linkTile(
                              icon: Icons.support_agent_rounded,
                              iconColor: const Color(0xFF0E7490),
                              iconBg: const Color(0xFFEAFDFF),
                              title: l10n.getVariableText(
                                ruText: 'Написать нам',
                                kyText: 'Бизге жазыңыз',
                              ),
                              subtitle: l10n.getVariableText(
                                ruText: 'WhatsApp поддержка',
                                kyText: 'WhatsApp колдоо',
                              ),
                              onTap: _openSupport,
                            ),
                            _linkTile(
                              icon: Icons.camera_alt_outlined,
                              iconColor: const Color(0xFFDB2777),
                              iconBg: const Color(0xFFFDF2F8),
                              title: 'Instagram',
                              subtitle: '@ekbkg.official',
                              onTap: _openInstagram,
                              showDivider: false,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      FutureBuilder<PackageInfo>(
                        future: _packageFuture,
                        builder: (context, snap) {
                          final info = snap.data;
                          if (info == null) {
                            return const SizedBox.shrink();
                          }
                          return Text(
                            l10n.getVariableText(
                              ruText:
                                  'Версия ${info.version} (${info.buildNumber})',
                              kyText:
                                  'Версия ${info.version} (${info.buildNumber})',
                            ),
                            textAlign: TextAlign.center,
                            style: EkbTypography.inter(
                              fontSize: 12,
                              color: _text2,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
