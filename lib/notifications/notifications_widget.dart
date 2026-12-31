import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '/components/ekb_no_photo.dart';
import '/dbdd/category_block_background.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/services/category_subscriptions.dart';
import '/services/ekb_image_cache.dart';
import '/services/ekb_image_url.dart';
import '/services/notifications_feed.dart';
import '/theme/ekb_breakpoints.dart';
import '/theme/ekb_typography.dart';

/// Лента уведомлений: новые объявления в выбранных категориях, комментарии
/// к моим объявлениям и ответы мне. Выбор категорий — под шестерёнкой.
class NotificationsWidget extends StatefulWidget {
  const NotificationsWidget({super.key});

  static String routeName = 'notifications';
  static String routePath = '/notifications';

  @override
  State<NotificationsWidget> createState() => _NotificationsWidgetState();
}

class _NotificationsWidgetState extends State<NotificationsWidget> {
  static const _blue = Color(0xFF1A56DB);
  static const _text = Color(0xFF0F172A);
  static const _text2 = Color(0xFF475569);
  static const _border = Color(0xFFE5E9F0);
  static const _newBg = Color(0xFFEFF5FF);
  static const _red = Color(0xFFEF4444);

  /// Что было просмотрено до этого захода: новее — с красной точкой.
  DateTime? _seenBefore;
  bool _ready = false;
  bool _failed = false;
  bool _hasCategories = true;

  @override
  void initState() {
    super.initState();
    NotificationsFeed.items.addListener(_onItems);
    NotificationsFeed.hasNew.addListener(_onHasNew);
    _open();
  }

  @override
  void dispose() {
    NotificationsFeed.items.removeListener(_onItems);
    NotificationsFeed.hasNew.removeListener(_onHasNew);
    super.dispose();
  }

  Future<void> _open() async {
    _seenBefore = await NotificationsFeed.seenAt();
    if (!mounted) return;
    setState(() => _ready = true);
    await _reload();
  }

  Future<void> _reload() async {
    final categories = await CategorySubscriptions.load();
    final ok = await NotificationsFeed.refresh(force: true);
    if (!mounted) return;
    setState(() {
      _hasCategories = categories.isNotEmpty;
      _failed = !ok;
    });
    unawaited(NotificationsFeed.markSeen());
  }

  /// Пуш пришёл при открытой ленте — строка появляется сразу.
  void _onItems() {
    if (!mounted) return;
    setState(() {});
  }

  /// Новое появилось, пока лента открыта, — его уже видят, точка не нужна.
  void _onHasNew() {
    if (_ready && NotificationsFeed.hasNew.value) {
      unawaited(NotificationsFeed.markSeen());
    }
  }

  Future<void> _openSettings() async {
    await context.pushNamed(NotificationSettingsWidget.routeName);
    if (mounted) await _reload();
  }

  void _openItem(FeedItem item) {
    context.pushNamed(
      PagpageWidget.routeName,
      queryParameters: {
        'idproductpage': serializeParam(item.listingId, ParamType.String),
        'src': 'notifications',
      }.withoutNulls,
    );
  }

  String _t(String ru, String ky) =>
      FFLocalizations.of(context).getVariableText(ruText: ru, kyText: ky);

  String _time(DateTime at) {
    final passed = DateTime.now().difference(at);
    if (passed.inMinutes < 1) return _t('Только что', 'Азыр эле');
    if (passed.inHours < 1) {
      return _t('${passed.inMinutes} мин', '${passed.inMinutes} мүн');
    }
    if (passed.inHours < 24) {
      return _t('${passed.inHours} ч', '${passed.inHours} саат');
    }
    return formatListingShortDate(context, at);
  }

  Widget _circleButton(IconData icon, String label, VoidCallback onTap) {
    return IconButton(
      onPressed: onTap,
      tooltip: label,
      icon: Icon(icon, color: Colors.white, size: 22),
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.15),
      ),
    );
  }

  Widget _header() {
    return EkbAppBarBackground(
      padding: EdgeInsets.fromLTRB(
          12, MediaQuery.paddingOf(context).top + 10, 12, 14),
      child: Center(
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: EkbBreakpoints.maxFormWidth),
          child: Row(
            children: [
              _circleButton(
                Icons.arrow_back_rounded,
                _t('Назад', 'Артка'),
                () => context.safePop(),
              ),
              const SizedBox(width: 8),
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
              _circleButton(
                Icons.settings_rounded,
                _t('Настройки уведомлений', 'Билдирмелердин жөндөөлөрү'),
                _openSettings,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _thumb(FeedItem item) {
    final url = item.imageUrl ?? '';
    final empty = EkbNoPhoto(categoryId: item.categoryId);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 60,
        height: 60,
        child: url.isEmpty
            ? empty
            : CachedNetworkImage(
                imageUrl: ekbStorageThumbUrl(url),
                cacheManager: EkbImageCacheManager.instance,
                fit: BoxFit.cover,
                memCacheWidth:
                    (60 * MediaQuery.devicePixelRatioOf(context)).round(),
                fadeInDuration: Duration.zero,
                placeholder: (_, __) => const ColoredBox(color: _border),
                errorWidget: (_, __, ___) => empty,
              ),
      ),
    );
  }

  Widget _tile(FeedItem item) {
    final seen = _seenBefore;
    final isNew = seen != null && item.createdAt.isAfter(seen);
    final radius = BorderRadius.circular(18);
    final (icon, label) = switch (item.kind) {
      FeedKind.listing => (
          Icons.fiber_new_rounded,
          _t('Новое объявление', 'Жаңы жарыя')
        ),
      FeedKind.comment => (
          Icons.chat_bubble_rounded,
          _t('Комментарий к вашему объявлению', 'Жарыяңызга комментарий')
        ),
      FeedKind.reply => (
          Icons.reply_rounded,
          _t('Вам ответили', 'Сизге жооп беришти')
        ),
    };
    final details = switch (item.kind) {
      FeedKind.listing => [
          if (!isNegotiatedPrice(item.price))
            formatListingPriceLabel(context, item.price),
          if ((item.city ?? '').isNotEmpty) item.city!,
        ].join(' · '),
      _ => item.userName.isEmpty ? item.text : '${item.userName}: ${item.text}',
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: isNew ? _newBg : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: _border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openItem(item),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _thumb(item),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(icon, size: 16, color: _blue),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: EkbTypography.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _blue,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _time(item.createdAt),
                            style: EkbTypography.inter(
                              fontSize: 12,
                              color: _text2,
                            ),
                          ),
                          if (isNew) ...[
                            const SizedBox(width: 6),
                            Semantics(
                              label: _t('Новое', 'Жаңы'),
                              child: const CircleAvatar(
                                radius: 4,
                                backgroundColor: _red,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: EkbTypography.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: _text,
                        ),
                      ),
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          details,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: EkbTypography.inter(
                            fontSize: 14,
                            height: 1.35,
                            color: _text2,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _message({
    required IconData icon,
    required String title,
    required String text,
    required String button,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 72, 12, 24),
      child: Column(
        children: [
          CircleAvatar(
            radius: 36,
            backgroundColor: _newBg,
            child: Icon(icon, size: 34, color: _blue),
          ),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: EkbTypography.inter(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: _text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            text,
            textAlign: TextAlign.center,
            style: EkbTypography.inter(
              fontSize: 14,
              height: 1.45,
              color: _text2,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: _blue,
              foregroundColor: Colors.white,
              minimumSize: const Size(200, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: EkbTypography.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(button),
          ),
        ],
      ),
    );
  }

  Widget _empty() {
    if (!_hasCategories) {
      return _message(
        icon: Icons.notifications_active_rounded,
        title: _t('Что вам интересно?', 'Сизге эмне кызык?'),
        text: _t(
          'Выберите категории, и новые объявления появятся здесь.',
          'Категорияларды тандаңыз, жаңы жарыялар ушул жерде чыгат.',
        ),
        button: _t('Выбрать категории', 'Категория тандоо'),
        onTap: _openSettings,
      );
    }
    return _message(
      icon: Icons.notifications_none_rounded,
      title: _t('Пока ничего нового', 'Азырынча жаңылык жок'),
      text: _t(
        'Здесь будут новые объявления и ответы на комментарии за неделю.',
        'Бул жерде бир жумадагы жаңы жарыялар жана комментарийлерге жооптор чыгат.',
      ),
      button: _t('Изменить категории', 'Категорияларды өзгөртүү'),
      onTap: _openSettings,
    );
  }

  Widget _body() {
    final items = NotificationsFeed.items.value;
    if (_ready && items == null && _failed) {
      return _scroll([
        _message(
          icon: Icons.wifi_off_rounded,
          title: _t('Не удалось загрузить', 'Жүктөлбөй калды'),
          text: _t(
            'Проверьте интернет и попробуйте ещё раз.',
            'Интернетти текшерип, кайра аракет кылыңыз.',
          ),
          button: _t('Повторить', 'Кайталоо'),
          onTap: () {
            setState(() => _failed = false);
            _reload();
          },
        ),
      ]);
    }
    if (!_ready || items == null) {
      return const Center(child: CircularProgressIndicator(color: _blue));
    }
    if (items.isEmpty) return _scroll([_empty()]);
    return _scroll([for (final item in items) _tile(item)]);
  }

  Widget _scroll(List<Widget> children) {
    return RefreshIndicator(
      color: _blue,
      onRefresh: _reload,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
        itemCount: children.length,
        itemBuilder: (_, i) => Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: EkbBreakpoints.maxFormWidth),
            child: children[i],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          _header(),
          Expanded(child: _body()),
        ],
      ),
    );
  }
}
