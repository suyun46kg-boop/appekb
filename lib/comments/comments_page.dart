import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '/auth/supabase_auth/auth_util.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/services/comments_service.dart';
import '/services/moderation_service.dart';
import '/theme/ekb_typography.dart';

String _t(BuildContext context, String ru, String ky) =>
    FFLocalizations.of(context).getVariableText(ruText: ru, kyText: ky);

String commentDate(BuildContext context, DateTime? d) {
  if (d == null) return '';
  final sameYear = d.year == DateTime.now().year;
  return dateTimeFormat(sameYear ? 'd MMM, HH:mm' : 'd MMM y, HH:mm', d,
      locale: FFLocalizations.of(context).languageCode);
}

/// Один комментарий: имя, дата, текст и меню «⋯» (удалить / пожаловаться /
/// заблокировать).
class CommentTile extends StatelessWidget {
  const CommentTile({
    super.key,
    required this.comment,
    required this.sellerId,
    this.onChanged,
    this.maxLines,
  });

  final ListingComment comment;

  /// Автор объявления: может удалять комментарии под своим объявлением.
  final String sellerId;
  final VoidCallback? onChanged;
  final int? maxLines;

  bool get _isMine => comment.userId == currentUserUid;
  bool get _isSeller => comment.userId == sellerId && sellerId.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final name = comment.userName.isEmpty
        ? _t(context, 'Пользователь', 'Колдонуучу')
        : comment.userName;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: const Color(0xFFEEF3FF),
            child: Text(
              name.characters.first.toUpperCase(),
              style: EkbTypography.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: EkbTypography.brandBlue),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: EkbTypography.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: EkbTypography.textPrimary)),
                    ),
                    if (_isSeller) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF3),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(_t(context, 'продавец', 'сатуучу'),
                            style: EkbTypography.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF15803D))),
                      ),
                    ],
                    const SizedBox(width: 6),
                    Text(commentDate(context, comment.createdAt),
                        style: EkbTypography.inter(
                            fontSize: 12, color: const Color(0xFF6D7180))),
                  ],
                ),
                const SizedBox(height: 2),
                Text(comment.text,
                    maxLines: maxLines,
                    overflow: maxLines == null ? null : TextOverflow.ellipsis,
                    style: EkbTypography.inter(
                        fontSize: 14,
                        height: 1.4,
                        color: EkbTypography.textPrimary)),
              ],
            ),
          ),
          IconButton(
            tooltip: _t(context, 'Действия', 'Аракеттер'),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.more_horiz_rounded,
                color: Color(0xFF9AA0AD)),
            onPressed: () => _menu(context),
          ),
        ],
      ),
    );
  }

  Future<void> _menu(BuildContext context) async {
    final canDelete = _isMine || (sellerId.isNotEmpty && sellerId == currentUserUid);
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canDelete)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded),
                title: Text(_t(context, 'Удалить', 'Өчүрүү')),
                onTap: () => Navigator.pop(sheet, 'delete'),
              ),
            if (!_isMine) ...[
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: Text(_t(context, 'Пожаловаться', 'Даттануу')),
                onTap: () => Navigator.pop(sheet, 'report'),
              ),
              ListTile(
                leading: const Icon(Icons.block_rounded),
                title: Text(_t(context, 'Заблокировать автора',
                    'Авторду бөгөттөө')),
                onTap: () => Navigator.pop(sheet, 'block'),
              ),
            ],
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    if (action != 'delete' && currentUserUid.isEmpty) {
      context.pushNamed(RegistrasiaWidget.routeName);
      return;
    }
    String done;
    try {
      switch (action) {
        case 'delete':
          await CommentsService.delete(comment.id);
          if (!context.mounted) return;
          done = _t(context, 'Комментарий удалён', 'Комментарий өчүрүлдү');
        case 'report':
          await CommentsService.report(comment.id, 'inappropriate');
          if (!context.mounted) return;
          done = _t(context, 'Жалоба отправлена. Спасибо!',
              'Даттануу жөнөтүлдү. Рахмат!');
        default:
          await ModerationService.blockUser(comment.userId);
          if (!context.mounted) return;
          done = _t(context, 'Автор заблокирован — его комментарии скрыты',
              'Автор бөгөттөлдү — анын комментарийлери жашырылды');
      }
    } catch (e) {
      debugPrint('Comment action failed: $e');
      if (!context.mounted) return;
      done = _t(context, 'Не получилось. Проверьте интернет',
          'Болбой калды. Интернетти текшериңиз');
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Text(done),
    ));
    onChanged?.call();
  }
}

/// Все комментарии объявления и поле «Написать комментарий».
class CommentsPage extends StatefulWidget {
  const CommentsPage({
    super.key,
    required this.listingId,
    required this.sellerId,
    this.autofocus = false,
  });

  final String listingId;
  final String sellerId;
  final bool autofocus;

  @override
  State<CommentsPage> createState() => _CommentsPageState();
}

class _CommentsPageState extends State<CommentsPage> {
  late Future<List<ListingComment>> _future;
  final _input = TextEditingController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _future = CommentsService.load(widget.listingId, limit: 200);
    ModerationService.revision.addListener(_reload);
  }

  @override
  void dispose() {
    ModerationService.revision.removeListener(_reload);
    _input.dispose();
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() =>
        _future = CommentsService.load(widget.listingId, limit: 200));
  }

  Future<void> _send() async {
    if (currentUserUid.isEmpty) {
      context.pushNamed(RegistrasiaWidget.routeName);
      return;
    }
    if (validateComment(_input.text) != null || _sending) return;
    setState(() => _sending = true);
    try {
      await CommentsService.add(widget.listingId, _input.text);
      if (!mounted) return;
      _input.clear();
      HapticFeedback.lightImpact();
      _reload();
    } catch (e) {
      debugPrint('Comment send failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(_t(context, 'Не отправилось. Проверьте интернет',
              'Жөнөтүлгөн жок. Интернетти текшериңиз')),
        ));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final guest = currentUserUid.isEmpty;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        foregroundColor: EkbTypography.textPrimary,
        title: Text(_t(context, 'Комментарии', 'Комментарийлер'),
            style: EkbTypography.inter(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: EkbTypography.textPrimary)),
      ),
      body: Column(
        children: [
          Expanded(
            child: FutureBuilder<List<ListingComment>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: TextButton(
                      onPressed: _reload,
                      child: Text(
                          FFLocalizations.of(context).getText('srchret1')),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final list = snapshot.data!;
                if (list.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _t(context, 'Пока нет комментариев. Будьте первым!',
                            'Азырынча комментарийлер жок. Биринчи болуңуз!'),
                        textAlign: TextAlign.center,
                        style: EkbTypography.inter(
                            fontSize: 15, color: const Color(0xFF6D7180)),
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
                  itemCount: list.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: Color(0xFFEFF1F5)),
                  itemBuilder: (_, i) => CommentTile(
                    comment: list[i],
                    sellerId: widget.sellerId,
                    onChanged: _reload,
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE6E8EE))),
              ),
              child: guest
                  ? SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        onPressed: () =>
                            context.pushNamed(RegistrasiaWidget.routeName),
                        child: Text(_t(
                            context,
                            'Войдите, чтобы написать комментарий',
                            'Комментарий жазуу үчүн кириңиз')),
                      ),
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _input,
                            autofocus: widget.autofocus,
                            minLines: 1,
                            maxLines: 4,
                            maxLength: kCommentMaxLength,
                            textCapitalization: TextCapitalization.sentences,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: _t(context, 'Написать комментарий…',
                                  'Комментарий жазуу…'),
                              counterText: '',
                              filled: true,
                              fillColor: const Color(0xFFF5F6FA),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(20),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: _t(context, 'Отправить', 'Жөнөтүү'),
                          onPressed:
                              validateComment(_input.text) == null && !_sending
                                  ? _send
                                  : null,
                          icon: _sending
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2))
                              : const Icon(Icons.send_rounded,
                                  color: EkbTypography.brandBlue),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
