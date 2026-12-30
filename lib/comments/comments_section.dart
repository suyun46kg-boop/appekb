import 'package:flutter/material.dart';

import '/flutter_flow/flutter_flow_util.dart';
import '/services/comments_service.dart';
import '/services/moderation_service.dart';
import '/theme/ekb_typography.dart';
import 'comments_page.dart';

/// Блок «Комментарии» на странице объявления: 3 последних, «Все
/// комментарии» и «Написать». Показывается, только когда комментарии
/// включены (kCommentsEnabled).
class CommentsSection extends StatefulWidget {
  const CommentsSection({
    super.key,
    required this.listingId,
    required this.sellerId,
  });

  final String listingId;
  final String sellerId;

  @override
  State<CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends State<CommentsSection> {
  static const _preview = 3;
  late Future<List<ListingComment>> _future;

  @override
  void initState() {
    super.initState();
    _future = CommentsService.load(widget.listingId, limit: 51);
    CommentsService.revision.addListener(_reload);
    ModerationService.revision.addListener(_reload);
  }

  @override
  void dispose() {
    CommentsService.revision.removeListener(_reload);
    ModerationService.revision.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = CommentsService.load(widget.listingId, limit: 51);
    });
  }

  String _t(String ru, String ky) =>
      FFLocalizations.of(context).getVariableText(ruText: ru, kyText: ky);

  void _openAll({bool write = false, ListingComment? replyTo}) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CommentsPage(
        listingId: widget.listingId,
        sellerId: widget.sellerId,
        autofocus: write || replyTo != null,
        replyTo: replyTo,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ListingComment>>(
      future: _future,
      builder: (context, snapshot) {
        // Нет сети — блок просто не показываем, страница объявления важнее.
        if (snapshot.hasError) return const SizedBox.shrink();
        final list = snapshot.data ?? const <ListingComment>[];
        final loading = !snapshot.hasData;
        final more = list.length > 50 ? '50+' : '${list.length}';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    list.isEmpty
                        ? _t('Комментарии', 'Комментарийлер')
                        : '${_t('Комментарии', 'Комментарийлер')} · $more',
                    style: EkbTypography.inter(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: EkbTypography.textPrimary),
                  ),
                ),
                if (list.length > _preview)
                  TextButton(
                    onPressed: _openAll,
                    child: Text(_t('Все', 'Баары')),
                  ),
              ],
            ),
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(
                    child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))),
              )
            else if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Text(
                  _t('Задайте вопрос продавцу — ответ увидят все.',
                      'Сатуучуга суроо бериңиз — жоопту баары көрөт.'),
                  style: EkbTypography.inter(
                      fontSize: 14, color: const Color(0xFF6D7180)),
                ),
              )
            else
              for (final c in list.take(_preview))
                CommentTile(
                  comment: c,
                  sellerId: widget.sellerId,
                  // Удаление и блокировку блок и так ловит через revision.
                  maxLines: 3,
                  onReply: () => _openAll(replyTo: c),
                  replyToName: replyNameFor(
                      context, c, {for (final x in list) x.id: x}),
                ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _openAll(write: true),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                label: Text(_t('Написать комментарий', 'Комментарий жазуу')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: EkbTypography.brandBlue,
                  side: const BorderSide(color: Color(0xFFD6DEF5)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
