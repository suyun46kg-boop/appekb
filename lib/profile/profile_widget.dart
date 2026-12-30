import '/auth/supabase_auth/auth_util.dart';
import '/backend/supabase/supabase.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/services/analytics_service.dart';
import '/index.dart';
import '/main.dart';
import '/searchpage22/searchpage22_model.dart';
import '/services/ekb_image_cache.dart';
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

  // Стиль iOS «Настройки»: серый фон, белые сгруппированные списки,
  // приглушённые подписи, красные деструктивные действия.
  static const _bg = Color(0xFFF2F2F7);
  static const _card = Colors.white;
  static const _blue = Color(0xFF1A56DB);
  static const _red = Color(0xFFFF3B30);
  static const _text = Color(0xFF111827);
  static const _secondary = Color(0xFF8E8E93);
  static const _chevron = Color(0xFFC7C7CC);
  static const _separator = Color(0xFFE5E5EA);
  static const _avatarBg = Color(0xFFE5EDFB);
  static const _hPad = 16.0;
  static const _radius = 12.0;

  String? _userName;
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => ProfileModel());
    _loadUserName();
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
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

  String _userInitials() {
    final name = _userName ?? currentUserEmail.split('@').first;
    if (name.isEmpty || name == '...') return '?';
    if (name.length >= 2) return name.substring(0, 2).toUpperCase();
    return name.substring(0, 1).toUpperCase();
  }

  /// Первая буква заглавная: часть переводов записана строчными.
  String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  // ---------- Шапка ----------

  /// Аватар и имя по центру.
  Widget _profileHeader(String photoUrl) {
    final name = valueOrDefault<String>(_userName, '');
    return Column(
      children: [
        _avatar(photoUrl),
        if (name.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: _text,
            ),
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _avatar(String photoUrl) {
    return ClipOval(
      child: SizedBox(
        width: 96,
        height: 96,
        child: photoUrl.isNotEmpty
            ? CachedNetworkImage(
                imageUrl: photoUrl,
                cacheManager: EkbImageCacheManager.instance,
                fit: BoxFit.cover,
                memCacheWidth: 288,
                errorWidget: (_, __, ___) => _avatarFallback(),
              )
            : _avatarFallback(),
      ),
    );
  }

  Widget _avatarFallback() {
    return Container(
      color: _avatarBg,
      alignment: Alignment.center,
      child: Text(
        _userInitials(),
        style: GoogleFonts.inter(
          fontSize: 32,
          fontWeight: FontWeight.w600,
          color: _blue,
        ),
      ),
    );
  }

  // ---------- Гостевой блок ----------

  Widget _guestCard(BuildContext context) {
    final l10n = FFLocalizations.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(_radius),
      ),
      child: Column(
        children: [
          const Icon(Icons.account_circle_rounded, size: 64, color: _chevron),
          const SizedBox(height: 12),
          Text(
            l10n.getVariableText(
              ruText: 'Войдите в аккаунт',
              kyText: 'Аккаунтка кириңиз',
            ),
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: _text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.getVariableText(
              ruText:
                  'Чтобы подавать объявления, сохранять избранное и общаться с продавцами',
              kyText:
                  'Жарыяларды жайгаштыруу жана сатуучулар менен байланышуу үчүн',
            ),
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 15,
              color: _secondary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: () => context.pushNamed(RegistrasiaWidget.routeName),
              style: ElevatedButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(_radius),
                ),
              ),
              child: Text(
                l10n.getVariableText(
                  ruText: 'Войти / Зарегистрироваться',
                  kyText: 'Кирүү / Катталуу',
                ),
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Группы и строки ----------

  /// Белая группа со скруглёнными углами и необязательным заголовком сверху.
  Widget _group({String? label, required List<Widget> children}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(
              label,
              style: GoogleFonts.inter(fontSize: 13, color: _secondary),
            ),
          ),
        Container(
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(_radius),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        ),
      ],
    );
  }

  /// Строка со значком, названием и шевроном. Разделитель начинается
  /// от текста, а не от края, как в iOS.
  Widget _row({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool showDivider = true,
    Widget? trailing,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              child: Row(
                children: [
                  Container(
                    width: 29,
                    height: 29,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _blue,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(icon, color: Colors.white, size: 17),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _cap(title),
                      style: GoogleFonts.inter(
                        fontSize: 16,
                        color: _text,
                      ),
                    ),
                  ),
                  trailing ??
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: _chevron,
                        size: 22,
                      ),
                ],
              ),
            ),
          ),
        ),
        if (showDivider)
          const Divider(
            height: 1,
            thickness: 0.5,
            indent: 57,
            endIndent: 0,
            color: _separator,
          ),
      ],
    );
  }

  Widget _languageCheck(bool selected) {
    if (!selected) return const SizedBox(width: 22, height: 22);
    return const Icon(
      Icons.check_rounded,
      color: _blue,
      size: 22,
    );
  }

  /// Одиночное действие по центру группы (выход, удаление аккаунта).
  Widget _actionRow({
    required String title,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 50),
        child: Center(
          child: Text(
            title,
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: _red,
            ),
          ),
        ),
      ),
    );
  }

  // ---------- Действия ----------

  /// «Пригласить друга»: системное окно «Поделиться» с текстом на языке
  /// приложения и ссылкой на скачивание.
  Future<void> _inviteFriend(BuildContext tileContext) async {
    AnalyticsService.track('share_tap', {'source': 'profile'});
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

    // Пока сессия жива — отвязываем пуш-токен, иначе он останется
    // за уже удалённым аккаунтом. История поиска тоже не должна
    // достаться следующему человеку.
    await PushNotificationService.unlinkDeviceToken();
    await Searchpage22Model.clearStoredRecentSearches();
    if (!context.mounted) return;

    GoRouter.of(context).prepareAuthEvent();
    await authManager.deleteUser(context);
  }

  Future<void> _logout(BuildContext context) async {
    // Роутер берём сразу: если за время ожидания человек уйдёт
    // на другую вкладку, экран профиля закроется, но выход из
    // аккаунта всё равно должен произойти.
    final router = GoRouter.of(context);
    safeSetState(() => _loggingOut = true);
    // Пока сессия жива — отвязываем токен пушей и стираем
    // историю поиска, чтобы они не достались следующему.
    await PushNotificationService.unlinkDeviceToken();
    await Searchpage22Model.clearStoredRecentSearches();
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
  }

  // ---------- Сборка ----------

  @override
  Widget build(BuildContext context) {
    final l10n = FFLocalizations.of(context);
    final loggedIn = currentUserUid.isNotEmpty;

    return GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
        FocusManager.instance.primaryFocus?.unfocus();
      },
      child: Scaffold(
        key: scaffoldKey,
        backgroundColor: _bg,
        body: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            child: Center(
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: EkbBreakpoints.maxFormWidth),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(_hPad, 16, _hPad, 100),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (loggedIn)
                        _profileHeader(currentUserPhoto)
                      else
                        _guestCard(context),
                      const SizedBox(height: 24),
                      _group(
                        label: l10n.getVariableText(
                          ruText: 'Язык',
                          kyText: 'Тил',
                        ),
                        children: [
                          _row(
                            icon: Icons.language_rounded,
                            title: 'Кыргызча',
                            trailing: _languageCheck(
                              l10n.languageCode == 'ky',
                            ),
                            onTap: () => setAppLanguage(context, 'ky'),
                          ),
                          _row(
                            icon: Icons.language_rounded,
                            title: 'Русский',
                            showDivider: false,
                            trailing: _languageCheck(
                              l10n.languageCode == 'ru',
                            ),
                            onTap: () => setAppLanguage(context, 'ru'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      if (loggedIn) ...[
                        _group(
                          label: l10n.getVariableText(
                            ruText: 'Мой аккаунт',
                            kyText: 'Менин аккаунтум',
                          ),
                          children: [
                            _row(
                              icon: Icons.list_alt_rounded,
                              title:
                                  l10n.getText('kiy9k1h8' /* Мои объявления */),
                              onTap: () => context.pushNamed(
                                MylistingWidget.routeName,
                                queryParameters: {
                                  'mylisid': serializeParam(
                                    currentUserUid,
                                    ParamType.String,
                                  ),
                                }.withoutNulls,
                              ),
                            ),
                            _row(
                              icon: Icons.favorite_border_rounded,
                              title: l10n.getText('favnavlbl'),
                              // Как нижняя панель: переключаем вкладку,
                              // а не сбрасываем все вкладки новым экраном.
                              onTap: () {
                                final nav = context
                                    .findAncestorStateOfType<NavBarPageState>();
                                if (nav != null) {
                                  nav.openTab(2);
                                } else {
                                  context.goNamed(FavoritesWidget.routeName);
                                }
                              },
                            ),
                            _row(
                              icon: Icons.notifications_rounded,
                              title: l10n.getVariableText(
                                ruText: 'Уведомления',
                                kyText: 'Билдирмелер',
                              ),
                              showDivider: false,
                              onTap: () => context.pushNamed(
                                NotificationSettingsWidget.routeName,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                      ],
                      _group(
                        label: l10n.getVariableText(
                          ruText: 'Помощь и информация',
                          kyText: 'Жардам жана маалымат',
                        ),
                        children: [
                          // Для всех, и для гостей: приглашение со
                          // ссылкой на скачивание.
                          Builder(
                            builder: (tileContext) => _row(
                              icon: Icons.person_add_alt_1_rounded,
                              title: l10n.getVariableText(
                                ruText: 'Пригласить друга',
                                kyText: 'Досуңду чакыр',
                              ),
                              onTap: () => _inviteFriend(tileContext),
                            ),
                          ),
                          _row(
                            icon: Icons.support_agent_rounded,
                            title: l10n.getText('wrj9lx0v' /* поддержка */),
                            onTap: _openSupport,
                          ),
                          _row(
                            icon: Icons.info_outline_rounded,
                            title: l10n.getVariableText(
                              ruText: 'О нас',
                              kyText: 'Биз жөнүндө',
                            ),
                            onTap: () =>
                                context.pushNamed(AboutWidget.routeName),
                          ),
                          _row(
                            icon: Icons.privacy_tip_outlined,
                            title: l10n.getText(
                              '6ay3t2sd' /* политика конфиденциальности */,
                            ),
                            onTap: () =>
                                context.pushNamed(PolitpageWidget.routeName),
                          ),
                          _row(
                            icon: Icons.cleaning_services_outlined,
                            title:
                                l10n.getText('clrcache01' /* Очистить кеш */),
                            showDivider: false,
                            onTap: () => _clearImageCache(context),
                          ),
                        ],
                      ),
                      if (loggedIn) ...[
                        const SizedBox(height: 24),
                        _group(
                          children: [
                            _actionRow(
                              title: l10n.getText('jfhc2a2b' /* Выйти */),
                              onTap:
                                  _loggingOut ? null : () => _logout(context),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        _group(
                          children: [
                            _actionRow(
                              title: _cap(l10n.getText(
                                'dltacnt01' /* удаление аккаунта */,
                              )),
                              onTap: () => _confirmDeleteAccount(context),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
