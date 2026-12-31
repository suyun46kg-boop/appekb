import '/dbdd/category_block_background.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/theme/ekb_breakpoints.dart';
import '/theme/ekb_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '/services/category_subscriptions.dart';
import '/services/push_notification_service.dart';

class NotificationSettingsWidget extends StatefulWidget {
  const NotificationSettingsWidget({super.key});

  static String routeName = 'notificationSettings';
  static String routePath = '/notification-settings';

  @override
  State<NotificationSettingsWidget> createState() =>
      _NotificationSettingsWidgetState();
}

class _NotificationSettingsWidgetState
    extends State<NotificationSettingsWidget> {
  static const _blue = Color(0xFF1A56DB);
  static const _text = Color(0xFF0F172A);
  static const _text2 = Color(0xFF475569);
  static const _border = Color(0xFFE5E9F0);
  static const _selectedBg = Color(0xFFEFF5FF);
  static const _selectedBorder = Color(0xFFBFD4FB);
  static const _pageHPad = 20.0;

  /// (id категории, картинка, ключ перевода названия).
  static const _categories = [
    (3, 'assets/images/categories/category_apartment.png', 'cukp48gd'),
    (2, 'assets/images/categories/category_job.png', 'me5sh2dc'),
    (14, 'assets/images/categories/category_border.png', '4lwpgqmm'),
    (1, 'assets/images/categories/category_auto.png', 'r4qsbrdp'),
    (13, 'assets/images/categories/category_entertainment.png', 'vp95t6yz'),
    (4, 'assets/images/categories/category_services.png', 'ccc9cors'),
    (9, 'assets/images/categories/category_sale_v2.png', 'pnpqtuk7'),
    (5, 'assets/images/categories/category_parttime.png', 'noun7do1'),
  ];

  final Set<int> _selected = {};
  bool _loaded = false;

  /// null — ещё не знаем: плашку не показываем, чтобы не мигала.
  bool? _notificationsOn;
  bool _enabling = false;

  /// При включении категории системный запрос показываем один раз за визит.
  bool _askedOnToggle = false;

  /// Записи идут по очереди: каждая читает и меняет один и тот же список.
  Future<void> _writes = Future.value();

  late final AppLifecycleListener _lifecycle;

  bool get _allOn => _selected.length == _categories.length;

  @override
  void initState() {
    super.initState();
    // Вернулись из настроек телефона — плашка должна исчезнуть сама.
    _lifecycle = AppLifecycleListener(onResume: _refreshPermission);
    _loadSelected();
    _refreshPermission();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _loadSelected() async {
    final ids = await CategorySubscriptions.load();
    if (!mounted) return;
    setState(() {
      // Только категории из списка: остальные подписки не трогаем.
      _selected.addAll(
        _categories.map((c) => c.$1).where(ids.contains),
      );
      _loaded = true;
    });
  }

  Future<void> _refreshPermission() async {
    final on = await PushNotificationService.isPermissionGranted();
    if (!mounted) return;
    setState(() => _notificationsOn = on);
  }

  String _t(String ru, String ky) =>
      FFLocalizations.of(context).getVariableText(ruText: ru, kyText: ky);

  String _categoryName(String key) {
    final name = FFLocalizations.of(context).getText(key);
    if (name.isEmpty) return name;
    return name[0].toUpperCase() + name.substring(1);
  }

  void _toggle(int id) {
    if (!_loaded) return;
    HapticFeedback.selectionClick();
    final on = !_selected.contains(id);
    setState(() => on ? _selected.add(id) : _selected.remove(id));
    _writes = _writes
        .then((_) => CategorySubscriptions.toggle(id, subscribed: on));
    if (on) _askPermissionOnce();
  }

  void _toggleAll() {
    if (!_loaded) return;
    HapticFeedback.selectionClick();
    final known = _categories.map((c) => c.$1).toSet();
    final on = !_allOn;
    setState(() => on ? _selected.addAll(known) : _selected.clear());
    _writes = _writes.then((_) async {
      // Подписки на категории, которых нет в этом списке, сохраняем.
      final others = (await CategorySubscriptions.load()).difference(known);
      await CategorySubscriptions.save({...others, if (on) ...known});
    });
    if (on) _askPermissionOnce();
  }

  /// Подписка без разрешения на уведомления ничего не даёт — спросим.
  /// В настройки телефона отсюда не уводим, для этого есть плашка.
  Future<void> _askPermissionOnce() async {
    if (_askedOnToggle || _enabling || _notificationsOn != false) return;
    _askedOnToggle = true;
    await PushNotificationService.requestPermission(openSettings: false);
    await _refreshPermission();
  }

  Future<void> _enableNotifications() async {
    if (_enabling) return;
    setState(() => _enabling = true);
    try {
      await PushNotificationService.enableNotifications();
      await _refreshPermission();
    } finally {
      if (mounted) setState(() => _enabling = false);
    }
  }

  Widget _header(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return EkbAppBarBackground(
      borderRadius: const BorderRadius.only(
        bottomLeft: Radius.circular(28),
        bottomRight: Radius.circular(28),
      ),
      padding: EdgeInsets.fromLTRB(_pageHPad, topPad + 12, _pageHPad, 28),
      child: Center(
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: EkbBreakpoints.maxFormWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  InkWell(
                    onTap: () => context.safePop(),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _t('Уведомления', 'Билдирмелер'),
                      style: EkbTypography.inter(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                _t(
                  'Выберите, что вам важно. О новых объявлениях сообщим сразу.',
                  'Сизге маанилүүсүн тандаңыз. Жаңы жарыялар чыкса, дароо кабарлайбыз.',
                ),
                style: EkbTypography.inter(
                  fontSize: 14,
                  color: Colors.white.withValues(alpha: 0.85),
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Уведомления запрещены в телефоне: без этого выбор категорий не работает.
  Widget _permissionBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7E6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFFE0A3)),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.notifications_off_rounded,
                color: Color(0xFFB45309),
                size: 24,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _t('Уведомления выключены', 'Билдирмелер өчүк'),
                      style: EkbTypography.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _t(
                        'Разрешите их, иначе новые объявления не придут.',
                        'Уруксат бериңиз, болбосо жаңы жарыялар келбейт.',
                      ),
                      style: EkbTypography.inter(
                        fontSize: 13,
                        height: 1.4,
                        color: _text2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _enabling ? null : _enableNotifications,
              style: FilledButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: EkbTypography.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(_t('Включить', 'Күйгүзүү')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary() {
    final count = _selected.length;
    final total = _categories.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _t('Включено $count из $total', '$total ичинен $count күйүк'),
              style: EkbTypography.inter(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _text2,
              ),
            ),
          ),
          TextButton(
            onPressed: _loaded ? _toggleAll : null,
            style: TextButton.styleFrom(
              foregroundColor: _blue,
              textStyle: EkbTypography.inter(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(
              _allOn
                  ? _t('Выключить все', 'Баарын өчүрүү')
                  : _t('Включить все', 'Баарын күйгүзүү'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(int index) {
    final (id, asset, nameKey) = _categories[index];
    final on = _selected.contains(id);
    final radius = BorderRadius.circular(18);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MergeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _toggle(id),
            borderRadius: radius,
            child: Ink(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: on ? _selectedBg : Colors.white,
                borderRadius: radius,
                border: Border.all(color: on ? _selectedBorder : _border),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 52,
                      height: 52,
                      color: const Color(0xFFF5F5F7),
                      child: Image.asset(asset, fit: BoxFit.cover),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      _categoryName(nameKey),
                      style: EkbTypography.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: _text,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    value: on,
                    activeTrackColor: _blue,
                    onChanged: (_) => _toggle(id),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SingleChildScrollView(
        child: Column(
          children: [
            _header(context),
            Center(
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: EkbBreakpoints.maxFormWidth),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    _pageHPad,
                    16,
                    _pageHPad,
                    16 + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: Column(
                    children: [
                      if (_notificationsOn == false) _permissionBanner(),
                      _summary(),
                      for (var i = 0; i < _categories.length; i++) _row(i),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
