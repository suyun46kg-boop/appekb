import '/auth/supabase_auth/auth_util.dart';
import '/backend/supabase/supabase.dart';
import '/components/interest_strip.dart';
import '/dbdd/category_block_background.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/main.dart';
import '/searchpage22/searchpage22_model.dart';
import '/services/ekb_image_cache.dart';
import '/services/interests_service.dart';
import '/services/push_notification_service.dart';
import '/services/share_links.dart';
import '/theme/ekb_breakpoints.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'profile_model.dart';
export 'profile_model.dart';

class ProfileWidget extends StatefulWidget {
  const ProfileWidget({super.key});

  static String routeName = 'Profile';
  static String routePath = '/profile';

  @override
  State<ProfileWidget> createState() => _ProfileWidgetState();
}

class _ProfileWidgetState extends State<ProfileWidget> {
  late ProfileModel _model;

  final scaffoldKey = GlobalKey<ScaffoldState>();

  static const _bg = Color(0xFFF1F4FB);
  static const _blue = Color(0xFF1A56DB);
  static const _text = Color(0xFF0F172A);
  static const _text3 = Color(0xFF94A3B8);
  static const _border = Color(0xFFE2E8F0);
  static const _pageHPad = 20.0;

  String? _userName;

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => ProfileModel());
    _loadUserName();
  }

  static final _supportUri = Uri.parse('https://wa.me/79964942099');

  Future<void> _openSupport() async {
    var opened = false;
    try {
      opened = await launchUrl(
        _supportUri,
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('Could not open support chat: $e');
    }
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(FFLocalizations.of(context).getText('supporterr')),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _loadUserName() async {
    if (currentUserUid.isEmpty) return;
    try {
      final rows = await UserTable().querySingleRow(
        queryFn: (q) => q.eqOrNull('id', currentUserUid),
      );
      if (!mounted) return;
      if (rows.isNotEmpty && (rows.first.name?.trim().isNotEmpty ?? false)) {
        safeSetState(() => _userName = rows.first.name!.trim());
      }
    } catch (e) {
      debugPrint('Error loading user name: $e');
    }
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  String _userInitials() {
    final name = _userName ?? currentUserEmail.split('@').first;
    if (name.isEmpty || name == '...') return '?';
    if (name.length >= 2) return name.substring(0, 2).toUpperCase();
    return name.substring(0, 1).toUpperCase();
  }

  Widget _header(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final guestGreeting = FFLocalizations.of(context).getVariableText(
      ruText: 'Добро пожаловать',
      kyText: 'Кош келиңиз',
    );
    final displayName = currentUserUid.isEmpty
        ? guestGreeting
        : valueOrDefault<String>(_userName, '...');

    return EkbAppBarBackground(
      padding: EdgeInsets.fromLTRB(_pageHPad, topPad + 14, _pageHPad, 52),
      child: Center(
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: EkbBreakpoints.maxHeaderWidth),
          child: Column(
            children: [
              Text(
                FFLocalizations.of(context).getText('wg3pzmio' /* профиль */),
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: 0.82),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _avatar(String photoUrl) {
    final hasPhoto = photoUrl.isNotEmpty;

    return Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: ClipOval(
        child: hasPhoto
            ? CachedNetworkImage(
                imageUrl: photoUrl,
                cacheManager: EkbImageCacheManager.instance,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                memCacheWidth: 264,
                errorWidget: (_, __, ___) => _avatarFallback(),
              )
            : _avatarFallback(),
      ),
    );
  }

  Widget _avatarFallback() {
    if (currentUserUid.isEmpty) {
      return Container(
        color: const Color(0xFFEEF3FF),
        alignment: Alignment.center,
        child: const Icon(
          Icons.person_outline_rounded,
          size: 40,
          color: _blue,
        ),
      );
    }
    return Container(
      color: const Color(0xFFEEF3FF),
      alignment: Alignment.center,
      child: Text(
        _userInitials(),
        style: GoogleFonts.inter(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: _blue,
        ),
      ),
    );
  }

  /// «Пригласить друга»: системное окно «Поделиться» с текстом на языке
  /// приложения и ссылкой на скачивание.
  Future<void> _inviteFriend(BuildContext tileContext) async {
    HapticFeedback.lightImpact();
    final box = tileContext.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: ekbInviteText(FFLocalizations.of(context).languageCode),
          // iPad: окно «Поделиться» открывается от этого пункта.
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      debugPrint('Invite share error: $e');
    }
  }

  Widget _menuTile({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required VoidCallback onTap,
    bool showDivider = true,
  }) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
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
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: _text,
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: _text3,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          const Divider(
            height: 1,
            thickness: 1,
            indent: 74,
            endIndent: 16,
            color: _border,
          ),
      ],
    );
  }

  Future<void> _clearImageCache(BuildContext context) async {
    await EkbImageCacheManager.clearAll();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          FFLocalizations.of(context).getText('clrcache02'),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          FFLocalizations.of(context).getText('dltacnt02'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              FFLocalizations.of(context).getText('dltacnt03'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              FFLocalizations.of(context).getText('dltacnt05'),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFDC2626),
            ),
            child: Text(
              FFLocalizations.of(context).getText('dltacnt04'),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) {
      return;
    }

    // История поиска и интересы хранятся на телефоне — после удаления
    // аккаунта они не должны достаться следующему человеку.
    await Searchpage22Model.clearStoredRecentSearches();
    await InterestsService.clear();
    InterestStrip.forget();
    if (!context.mounted) return;

    GoRouter.of(context).prepareAuthEvent();
    await authManager.deleteUser(context);
  }

  bool _loggingOut = false;

  Widget _logoutButton(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton.icon(
        // Защита от двойного нажатия: два выхода и два перехода.
        onPressed: _loggingOut
            ? null
            : () async {
                // Роутер берём сразу: если за время ожидания человек уйдёт
                // на другую вкладку, экран профиля закроется, но выход из
                // аккаунта всё равно должен произойти.
                final router = GoRouter.of(context);
                safeSetState(() => _loggingOut = true);
                // Пока сессия жива — отвязываем токен пушей и стираем
                // историю поиска, чтобы они не достались следующему.
                await PushNotificationService.unlinkDeviceToken();
                await Searchpage22Model.clearStoredRecentSearches();
                await InterestsService.clear();
                InterestStrip.forget();
                try {
                  router.prepareAuthEvent();
                  await authManager.signOut();
                } catch (e) {
                  debugPrint('Error during logout: $e');
                }
                try {
                  router.clearRedirectLocation();
                } catch (_) {}
                FFAppState().hh1 = false;

                if (!context.mounted) return;
                safeSetState(() => _loggingOut = false);
                context.goNamedAuth(DbddWidget.routeName, context.mounted);
              },
        icon: const Icon(Icons.logout_rounded, size: 20),
        label: Text(
          FFLocalizations.of(context).getText('jfhc2a2b' /* Выйти */),
          style: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFDC2626),
          side: const BorderSide(color: Color(0xFFFECACA)),
          backgroundColor: const Color(0xFFFFF1F2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  Widget _guestAuthBanner(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: const Color(0xFFEEF3FF),
              borderRadius: BorderRadius.circular(26),
            ),
            child: const Icon(
              Icons.account_circle_outlined,
              size: 32,
              color: _blue,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            FFLocalizations.of(context).getVariableText(
              ruText: 'Войдите в аккаунт',
              kyText: 'Аккаунтка кириңиз',
            ),
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: _text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            FFLocalizations.of(context).getVariableText(
              ruText:
                  'Чтобы подавать объявления, сохранять избранное и общаться с продавцами',
              kyText:
                  'Жарыяларды жайгаштыруу жана сатуучулар менен байланышуу үчүн',
            ),
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: _text3,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: () => context.pushNamed(RegistrasiaWidget.routeName),
              style: ElevatedButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                FFLocalizations.of(context).getVariableText(
                  ruText: 'Войти / Зарегистрироваться',
                  kyText: 'Кирүү / Катталуу',
                ),
                style: GoogleFonts.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photoUrl = currentUserPhoto;

    return GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
        FocusManager.instance.primaryFocus?.unfocus();
      },
      child: Scaffold(
        key: scaffoldKey,
        backgroundColor: _bg,
        body: SingleChildScrollView(
          child: Column(
            children: [
              _header(context),
              // Аватар наезжает на шапку на 36 px, но занимает в потоке
              // только оставшуюся часть, поэтому всё прокручивается вместе.
              Align(
                alignment: Alignment.bottomCenter,
                heightFactor: 52 / 88,
                child: _avatar(photoUrl),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                      maxWidth: EkbBreakpoints.maxFormWidth),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      _pageHPad,
                      0,
                      _pageHPad,
                      100,
                    ),
                    child: Column(
                      children: [
                        if (currentUserUid.isEmpty) _guestAuthBanner(context),
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _border),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x12000000),
                                blurRadius: 3,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              // Для всех, и для гостей: приглашение со
                              // ссылкой на скачивание.
                              Builder(
                                builder: (tileContext) => _menuTile(
                                  icon: Icons.person_add_alt_1_rounded,
                                  iconColor: const Color(0xFF15803D),
                                  iconBg: const Color(0xFFECFDF3),
                                  title: FFLocalizations.of(context)
                                      .getVariableText(
                                    ruText: 'Пригласить друга',
                                    kyText: 'Досуңду чакыр',
                                  ),
                                  onTap: () => _inviteFriend(tileContext),
                                ),
                              ),
                              _menuTile(
                                icon: Icons.list_alt_rounded,
                                iconColor: _blue,
                                iconBg: const Color(0xFFEEF3FF),
                                title: FFLocalizations.of(context).getText(
                                  'kiy9k1h8' /* Мои объявления */,
                                ),
                                onTap: () {
                                  if (currentUserUid.isEmpty) {
                                    context
                                        .pushNamed(RegistrasiaWidget.routeName);
                                    return;
                                  }
                                  context.pushNamed(
                                    MylistingWidget.routeName,
                                    queryParameters: {
                                      'mylisid': serializeParam(
                                        currentUserUid,
                                        ParamType.String,
                                      ),
                                    }.withoutNulls,
                                  );
                                },
                              ),
                              _menuTile(
                                icon: Icons.favorite_border_rounded,
                                iconColor: const Color(0xFFE11D48),
                                iconBg: const Color(0xFFFFF1F2),
                                title: FFLocalizations.of(context)
                                    .getText('favnavlbl'),
                                // Как нижняя панель: переключаем вкладку,
                                // а не сбрасываем все вкладки новым экраном.
                                onTap: () {
                                  final nav = context.findAncestorStateOfType<
                                      NavBarPageState>();
                                  if (nav != null) {
                                    nav.openTab(2);
                                  } else {
                                    context.goNamed(FavoritesWidget.routeName);
                                  }
                                },
                              ),
                              _menuTile(
                                icon: Icons.notifications_none_rounded,
                                iconColor: const Color(0xFF1A56DB),
                                iconBg: const Color(0xFFEEF3FF),
                                title:
                                    FFLocalizations.of(context).getVariableText(
                                  ruText: 'Уведомления',
                                  kyText: 'Билдирмелер',
                                ),
                                onTap: () => context.pushNamed(
                                  NotificationSettingsWidget.routeName,
                                ),
                              ),
                              _menuTile(
                                icon: Icons.support_agent_rounded,
                                iconColor: const Color(0xFF0E7490),
                                iconBg: const Color(0xFFEAFDFF),
                                title: FFLocalizations.of(context).getText(
                                  'wrj9lx0v' /* поддержка */,
                                ),
                                onTap: _openSupport,
                              ),
                              _menuTile(
                                icon: Icons.info_outline_rounded,
                                iconColor: _blue,
                                iconBg: const Color(0xFFEEF3FF),
                                title: FFLocalizations.of(context)
                                    .getVariableText(
                                  ruText: 'О нас',
                                  kyText: 'Биз жөнүндө',
                                ),
                                onTap: () => context.pushNamed(
                                  AboutWidget.routeName,
                                ),
                              ),
                              _menuTile(
                                icon: Icons.privacy_tip_outlined,
                                iconColor: const Color(0xFF6D28D9),
                                iconBg: const Color(0xFFF2ECFF),
                                title: FFLocalizations.of(context).getText(
                                  '6ay3t2sd' /* политика конфиденциальности */,
                                ),
                                onTap: () => context.pushNamed(
                                  PolitpageWidget.routeName,
                                ),
                              ),
                              _menuTile(
                                icon: Icons.cleaning_services_outlined,
                                iconColor: const Color(0xFF047857),
                                iconBg: const Color(0xFFECFDF5),
                                title: FFLocalizations.of(context).getText(
                                  'clrcache01' /* Очистить кеш */,
                                ),
                                showDivider: false,
                                onTap: () => _clearImageCache(context),
                              ),
                            ],
                          ),
                        ),
                        if (currentUserUid.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          _logoutButton(context),
                          const SizedBox(height: 24),
                          Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: _border),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: _menuTile(
                              icon: Icons.person_remove_outlined,
                              iconColor: const Color(0xFFB45309),
                              iconBg: const Color(0xFFFFF7ED),
                              title: FFLocalizations.of(context).getText(
                                'dltacnt01' /* удаление аккаунта */,
                              ),
                              showDivider: false,
                              onTap: () => _confirmDeleteAccount(context),
                            ),
                          ),
                        ],
                      ],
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
