import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '/backend/supabase/supabase.dart';
import '/components/dos_face.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/services/analytics_service.dart';
import '/services/ekb_image_url.dart';
import '/services/moderation_service.dart';
import '/theme/ekb_typography.dart';
import 'sabr_ai_parts.dart';
import 'sabr_engine.dart';
import 'sabr_query.dart';
import 'sabr_results.dart';
import 'sabr_server.dart';
import 'sabr_speech.dart';

/// Откуда брать объявления под запрос (в тестах подменяется).
typedef SabrPoolLoader = Future<List<SabrItem>> Function(SabrQuery query);

/// Экран Dos Ai: человек пишет своими словами, помощник показывает
/// объявления. Отвечает серверный агент. Разметку объявлений не делает.
/// Без агента — «сейчас не работает», без отката на правила телефона.
class SabrAiWidget extends StatefulWidget {
  const SabrAiWidget({super.key, this.loadPool = SabrEngine.fetchPool});

  static String routeName = 'sabr_ai';
  static String routePath = '/sabr_ai';

  final SabrPoolLoader loadPool;

  @override
  State<SabrAiWidget> createState() => _SabrAiWidgetState();
}

enum _Status { thinking, ready, failed }

/// Один обмен: сообщение человека и ответ под ним.
class _Turn {
  _Turn(this.userText, this.query, {this.wholeCityRequest});

  final String userText;

  /// Меняется чипами под ответом.
  SabrQuery query;

  /// Нажали «Весь город»: этот текст уходит серверу вместо [userText].
  final String? wholeCityRequest;

  final GlobalKey key = GlobalKey();
  _Status status = _Status.thinking;
  List<SabrItem> pool = const [];
  SabrResults results = const SabrResults(items: []);
  List<int> presets = const [];
  List<String> paragraphs = const [];

  /// Над кнопками «Квартира / Комната / Койка» нужна строка с вопросом.
  bool askAbove = false;

  /// Ответ готов: вопрос о типе жилья переносим из текста к кнопкам.
  void setReply(List<String> reply) {
    paragraphs = reply;
    askAbove = false;
    if (query.topic != SabrTopic.housing ||
        query.housingType != null ||
        results.items.isEmpty) {
      return;
    }
    final short = SabrSpeech.withoutTypeQuestion(reply);
    if (short != null) paragraphs = short;
    // Весь ответ — один этот вопрос: второй раз не спрашиваем.
    askAbove = short != null || !reply.last.trimRight().endsWith('?');
  }

  /// true — нет LLM / сервер; показываем «технические причины», не правила телефона.
  bool llmDown = false;

  /// Текст ответа допечатан — можно показывать карточки и чипы.
  bool typed = false;

  /// Человек просто общался: карточки и фильтры не показываем.
  bool chatOnly = false;

  /// Выдачу сузили чипом под ответом.
  bool refined = false;

  /// Сколько карточек показано.
  int visible = _pageSize;

  static const _pageSize = 5;
}

class _SabrAiWidgetState extends State<SabrAiWidget> {
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  final _scroll = ScrollController();
  final _turns = <_Turn>[];

  /// Растёт при «Новый чат»: ответы на старые вопросы отбрасываются.
  int _chat = 0;

  /// Не спамим админку одним и тем же сбоем каждую секунду.
  DateTime? _lastDownReportAt;

  bool get _busy => _turns.isNotEmpty && _turns.last.status == _Status.thinking;

  bool get _ky => FFLocalizations.of(context).languageCode == 'ky';
  SabrSpeech get _speech => SabrSpeech(ky: _ky);

  bool get _isTestPool => widget.loadPool != SabrEngine.fetchPool;
  String _t(String ru, String ky) => _ky ? ky : ru;

  @override
  void initState() {
    super.initState();
    _input.addListener(_onInputChanged);
    _inputFocus.addListener(_onInputChanged);
    ModerationService.revision.addListener(_dropBlockedSellers);
  }

  @override
  void dispose() {
    ModerationService.revision.removeListener(_dropBlockedSellers);
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (mounted) setState(() {});
  }

  /// Продавца заблокировали на другом экране — убираем его из всех ответов.
  void _dropBlockedSellers() {
    final blocked = ModerationService.blockedIdsNow;
    if (!mounted || blocked.isEmpty) return;
    setState(() {
      for (final turn in _turns) {
        turn.pool = [
          for (final item in turn.pool)
            if (!blocked.contains(item.row.userId ?? '')) item,
        ];
        turn.results = sabrFilter(turn.pool, turn.query);
      }
    });
  }

  void _newChat() {
    HapticFeedback.selectionClick();
    _inputFocus.unfocus();
    setState(() {
      _chat++;
      _turns.clear();
      _input.clear();
    });
  }

  // ---- Вопрос → ответ -------------------------------------------------------

  void _submitInput() {
    final text = _input.text.trim();
    if (text.isEmpty || _busy) return;
    _input.clear();
    _ask(text);
  }

  /// [query] — готовый запрос (кнопка уточнения); иначе разбираем [text].
  void _ask(String text, {SabrQuery? query, String? wholeCityRequest}) {
    if (_busy) return;
    final previous = _turns.isEmpty ? null : _turns.last.query;
    final turn = _Turn(
      text,
      query ?? parseSabrQuery(text, previous: previous),
      wholeCityRequest: wholeCityRequest,
    );
    _inputFocus.unfocus();
    setState(() => _turns.add(turn));
    // Вопрос уезжает к верху экрана — ответ появляется под ним.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = turn.key.currentContext;
      if (target == null || !mounted) return;
      Scrollable.ensureVisible(
        target,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    });
    _answer(turn);
  }

  /// «Весь город» — новый поиск: в прошлом ответе других районов может не быть.
  void _askWholeCity(SabrQuery query) {
    final district = query.district;
    if (district == null) return;
    HapticFeedback.selectionClick();
    _ask(
      _speech.wholeCity,
      query: SabrQuery(
        topic: query.topic,
        housingType: query.housingType,
        maxPrice: query.maxPrice,
        // Район мог остаться и в словах поиска.
        terms: [
          for (final term in query.terms)
            if (!district.mentionedIn(sabrNormalize(term))) term,
        ],
        offerOrSeek: query.offerOrSeek,
        forWhom: query.forWhom,
      ),
      wholeCityRequest: _speech.housingRequest(query.housingType),
    );
  }

  /// Не дождались: убираем вопрос, текст возвращаем в поле. Поздний ответ
  /// сервера отбросит [_isStale].
  void _cancel(_Turn turn) {
    HapticFeedback.selectionClick();
    setState(() => _turns.remove(turn));
    if (turn.wholeCityRequest == null && _input.text.trim().isEmpty) {
      _input.text = turn.userText;
      _input.selection = TextSelection.collapsed(offset: _input.text.length);
    }
  }

  bool _isStale(_Turn turn, int chat) =>
      !mounted || chat != _chat || !_turns.contains(turn);

  Future<void> _answer(_Turn turn) async {
    final chat = _chat;
    // Прод: только серверный агент. Без агента — «никто», без правил телефона.
    // Тесты (кастомный loadPool) — по-прежнему on-device.
    final useServer = kSabrServerEnabled && !_isTestPool;
    debugPrint('dos ai useServer=$useServer');
    if (useServer) {
      try {
        await Future.wait([
          _answerViaServer(turn, chat),
          Future<void>.delayed(const Duration(milliseconds: 700)),
        ]);
        return;
      } catch (e, st) {
        debugPrint('dos ai server failed (no on-device fallback): $e\n$st');
        if (_isStale(turn, chat)) return;
        _markLlmDown(turn, reason: e.toString());
        return;
      }
    }
    if (_isTestPool) {
      await _answerOnDevice(turn, chat);
      return;
    }
    _markLlmDown(turn, reason: 'server_disabled');
  }

  void _markLlmDown(_Turn turn, {required String reason}) {
    _reportDownToAdmin(reason: reason, message: turn.userText);
    if (!mounted) return;
    setState(() {
      turn
        ..llmDown = true
        ..status = _Status.failed;
    });
  }

  void _reportDownToAdmin({required String reason, required String message}) {
    final now = DateTime.now();
    final last = _lastDownReportAt;
    if (last != null && now.difference(last) < const Duration(minutes: 3)) {
      return;
    }
    _lastDownReportAt = now;
    AnalyticsService.track('sabr_ai_down', {
      'reason': reason.length > 160 ? reason.substring(0, 160) : reason,
      'message_len': message.length,
      'server': kSabrServerEnabled,
    });
  }

  /// Последний поиск в этом чате: после «спасибо» уточнение всё ещё к нему.
  _Turn? _lastSearchTurn(_Turn current) {
    for (var i = _turns.length - 1; i >= 0; i--) {
      final past = _turns[i];
      if (identical(past, current) || past.chatOnly) continue;
      if (past.status == _Status.ready) return past;
    }
    return null;
  }

  String _historyAssistantText(_Turn past) {
    final reply = [
      ...past.paragraphs,
      if (past.askAbove) _speech.typeQuestion,
    ].join('\n').trim();
    final cards = [
      for (var i = 0; i < past.results.items.length && i < 8; i++)
        '${i + 1}. ${past.results.items[i].row.title ?? ''}'
            '${past.results.items[i].row.price != null ? ' — ${past.results.items[i].row.price}' : ''}',
    ];
    if (cards.isEmpty) return reply;
    final shown = 'Показанные объявления:\n${cards.join('\n')}';
    return reply.isEmpty ? shown : '$reply\n$shown';
  }

  Future<void> _answerViaServer(_Turn turn, int chat) async {
    // «Весь город»: старый район из переписки не должен вернуться.
    final wholeCity = turn.wholeCityRequest;
    final history = [
      if (wholeCity == null)
        for (final past in _turns)
        if (!identical(past, turn) && past.status == _Status.ready) ...[
          {
            'role': 'user',
            'content': past.wholeCityRequest == null
                ? past.userText
                : '${past.wholeCityRequest} (${past.userText})',
          },
          {
            'role': 'assistant',
            'content': _historyAssistantText(past),
          },
        ],
    ];
    final previousTurn = wholeCity == null ? _lastSearchTurn(turn) : null;
    final previous = wholeCity == null ? previousTurn?.query : turn.query;
    final reply = await SabrServer.chat(
      message: wholeCity ?? turn.userText,
      ky: _ky,
      previous: previous,
      history: history,
      seenIds: [
        for (final item in previousTurn?.results.items ?? const <SabrItem>[])
          if (item.row.id != null) item.row.id!,
      ],
      shownListings: [
        for (final item in previousTurn?.results.items.take(8) ?? const <SabrItem>[])
          {
            'id': item.row.id ?? '',
            'title': item.row.title ?? '',
            'price': item.row.price?.toString() ?? '',
            'city': item.row.city ?? '',
          },
      ],
    );
    if (_isStale(turn, chat)) return;
    // Заглушка без нейросети — для пользователя это «не работает».
    if (reply.provider == 'stub') {
      throw StateError('sabr-chat: llm unavailable (stub)');
    }
    if (!turn.query.isEmpty) {
      AnalyticsService.track('search', {
        'query_len': turn.userText.length,
        'source': 'sabr_ai_server',
        'provider': reply.provider,
        'results': reply.results.items.length,
      });
    }
    final paragraphs = reply.paragraphs.isNotEmpty
        ? reply.paragraphs
        : _speech.reply(reply.query, reply.results);
    debugPrint(
      'dos ai server ok provider=${reply.provider} listings=${reply.results.items.length}',
    );
    // Порядок сервера не трогаем: после «подешевле» дешёвые идут первыми.
    final items = reply.results.items;
    setState(() {
      turn
        ..query = reply.query
        ..pool = items
        ..results = SabrResults(
          items: reply.chatOnly ? const [] : items,
          districtEmpty: reply.results.districtEmpty,
        )
        ..presets = const []
        ..chatOnly = reply.chatOnly
        ..llmDown = false
        ..setReply(paragraphs)
        ..status = _Status.ready;
    });
  }

  Future<void> _answerOnDevice(_Turn turn, int chat) async {
    final query = turn.query;
    List<SabrItem> pool = const [];
    var failed = false;
    try {
      final results = await Future.wait([
        // «Привет» и «спасибо» в базу не ходят.
        query.isEmpty ? Future.value(const <SabrItem>[]) : widget.loadPool(query),
        // Ответ не «мигает»: хотя бы короткая пауза «думаю».
        Future<void>.delayed(const Duration(milliseconds: 700)),
      ]);
      pool = results.first as List<SabrItem>;
    } catch (e) {
      debugPrint('dos ai load failed: $e');
      failed = true;
    }
    if (_isStale(turn, chat)) return;

    if (failed) {
      setState(() => turn.status = _Status.failed);
      return;
    }
    final filtered = sabrFilter(pool, query);
    if (!query.isEmpty) {
      AnalyticsService.track('search', {
        'query_len': turn.userText.length,
        'source': 'sabr_ai',
        'topic': query.topic.name,
        'results': filtered.items.length,
      });
    }
    setState(() {
      turn
        ..pool = pool
        ..results = filtered
        ..presets = const []
        ..setReply(_speech.reply(query, filtered))
        ..status = _Status.ready;
    });
  }

  void _retry(_Turn turn) {
    if (_busy) return;
    setState(() {
      turn
        ..llmDown = false
        ..status = _Status.thinking;
    });
    _answer(turn);
  }

  /// Чип под ответом: меняем условие и пересчитываем без похода в сеть.
  void _refine(_Turn turn, SabrQuery query) {
    HapticFeedback.selectionClick();
    setState(() {
      turn
        ..query = query
        ..refined = true
        ..results = sabrFilter(turn.pool, query)
        ..visible = _Turn._pageSize;
    });
  }

  void _openListing(SabrItem item) {
    final row = item.row;
    final image = _imageOf(row);
    context.pushNamed(
      PagpageWidget.routeName,
      queryParameters: {
        'idproductpage': serializeParam(row.id, ParamType.String),
        'src': 'sabr_ai',
        if (image.isNotEmpty)
          'previewImg':
              serializeParam(ekbStorageThumbUrl(image), ParamType.String),
        'previewTitle': serializeParam(row.title, ParamType.String),
        if (item.price != null)
          'previewPrice': serializeParam(
            formatListingPriceLabel(context, item.price),
            ParamType.String,
          ),
      }.withoutNulls,
    );
  }

  static String _imageOf(ListingsRow row) {
    final cover = row.img?.trim() ?? '';
    if (cover.isNotEmpty) return cover;
    final images = row.images;
    return images.isEmpty ? '' : images.first.trim();
  }

  // ---- Экран ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: SabrColors.header,
        body: Column(
          children: [
            SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: _buildHeader(),
                ),
              ),
            ),
            Expanded(
              child: SabrChatWallpaper(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _inputFocus.unfocus,
                      child: _turns.isEmpty ? _buildEmpty() : _buildChat(),
                    ),
                  ),
                ),
              ),
            ),
            DecoratedBox(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: Color(0x14000000)),
                ),
              ),
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: 10),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: _buildComposer(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final newChat = _t('Новый чат', 'Жаңы чат');
    final canGoBack = Navigator.of(context).canPop();
    return ColoredBox(
      color: SabrColors.header,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 2, 4, 6),
        child: Row(
          children: [
            if (canGoBack)
              IconButton(
                onPressed: () {
                  _inputFocus.unfocus();
                  context.safePop();
                },
                tooltip: _t('Назад', 'Артка'),
                icon: const Icon(Icons.arrow_back_rounded, size: 24),
                color: Colors.white,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              )
            else
              const SizedBox(width: 8),
            DosFace(size: 40, thinking: _busy),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Dos Ai',
                        style: EkbTypography.inter(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'бета',
                        style: EkbTypography.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    _t('поиск объявлений', 'жарнама издөө'),
                    style: EkbTypography.inter(
                      fontSize: 12.5,
                      color: const Color(0xCCFFFFFF),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: _turns.isEmpty ? null : _newChat,
              tooltip: newChat,
              icon: const Icon(Icons.add_rounded, size: 24),
              color: Colors.white,
              disabledColor: const Color(0x66FFFFFF),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bubble({required bool mine, required Widget child}) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: mine ? SabrColors.mine : Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(12),
              topRight: const Radius.circular(12),
              bottomLeft: Radius.circular(mine ? 12 : 2),
              bottomRight: Radius.circular(mine ? 2 : 12),
            ),
            boxShadow: const [
              BoxShadow(
                color: SabrColors.shadow,
                blurRadius: 5,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _greetingBubble() {
    return _bubble(
      mine: false,
      child: Text(
        _t(
          'Салам, друг! Я Dos Ai. Напишите, что нужно — найду.',
          'Салам, досум! Мен Dos Ai. Эмне керек экенин жазыңыз — табып берем.',
        ),
        style: EkbTypography.inter(
          fontSize: 15.5,
          height: 1.35,
          color: SabrColors.ink,
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 18),
      children: [
        _greetingBubble(),
        const SizedBox(height: 16),
        Text(
          _speech.examplesTitle,
          style: EkbTypography.inter(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: SabrColors.ink2,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final example in _speech.examples)
              SabrChip(
                label: example,
                selected: false,
                onTap: () {
                  HapticFeedback.selectionClick();
                  _ask(example);
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildChat() {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _greetingBubble(),
            const SizedBox(height: 10),
            for (final turn in _turns)
              ConstrainedBox(
                key: turn.key,
                // Последний вопрос можно поднять к самому верху, даже если
                // ответ под ним короткий.
                constraints: BoxConstraints(
                  minHeight:
                      identical(turn, _turns.last) ? constraints.maxHeight - 20 : 0,
                ),
                child: Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 16),
                  child: _buildTurn(turn),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTurn(_Turn turn) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SabrRise(
          child: _bubble(
            mine: true,
            child: Text(
              turn.userText,
              style: EkbTypography.inter(
                fontSize: 15.5,
                height: 1.35,
                color: SabrColors.ink,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        switch (turn.status) {
          _Status.thinking => _buildThinking(turn),
          _Status.failed => _buildFailed(turn),
          _Status.ready => _buildAnswer(turn),
        },
      ],
    );
  }

  Widget _buildThinking(_Turn turn) {
    return SabrRise(
      child: _Waiting(
        builder: (context, stage) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _bubble(
              mine: false,
              child: _SearchLoadingText(
                label: switch (stage) {
                  0 => _speech.thinking(turn.query),
                  1 => _speech.thinkingLong,
                  _ => _speech.thinkingVeryLong,
                },
                style: EkbTypography.inter(
                  fontSize: 15,
                  height: 1.35,
                  color: SabrColors.muted,
                ),
              ),
            ),
            if (stage > 0) ...[
              const SizedBox(height: 8),
              SabrChip(
                label: _speech.cancel,
                selected: false,
                onTap: () => _cancel(turn),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFailed(_Turn turn) {
    return SabrRise(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _bubble(
            mine: false,
            child: Text(
              turn.llmDown ? _speech.unavailable : _speech.loadFailed,
              style: EkbTypography.inter(
                fontSize: 15.5,
                height: 1.35,
                color: SabrColors.ink,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SabrChip(
                label: _speech.retry,
                selected: true,
                onTap: () => _retry(turn),
              ),
              SabrChip(
                label: _speech.openSearch,
                selected: false,
                onTap: () => context.pushNamed(Searchpage22Widget.routeName),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAnswer(_Turn turn) {
    final speech = _speech;
    final query = turn.query;
    final results = turn.results;
    final items = results.items;
    final shown = items.take(turn.visible).toList();
    final hidden = items.length - shown.length;
    final slots = speech.slots(
      query,
      wholeCity: turn.wholeCityRequest != null && query.district == null,
    );
    // Пустой ответ уже объяснён текстом; рамка нужна, только если всё убрал чип.
    final emptyBox = turn.refined && items.isEmpty
        ? speech.emptyBox(query, results)
        : null;
    final found = speech.found(query, results);
    final chips = _chips(turn);
    // Спрашиваем тип только у последнего ответа: на старые уже ответили.
    final askType = query.topic == SabrTopic.housing &&
        query.housingType == null &&
        items.isNotEmpty &&
        identical(turn, _turns.last);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _bubble(
          mine: false,
          child: SabrTypedText(
            paragraphs: turn.paragraphs,
            animate: !turn.typed,
            onDone: () {
              if (mounted) setState(() => turn.typed = true);
            },
          ),
        ),
        if (turn.typed && !turn.chatOnly) ...[
          if (slots.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: SabrRise(child: SabrSlots(slots: slots)),
            ),
          if (emptyBox != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: SabrRise(
                child: SabrEmptyBox(title: emptyBox.$1, hint: emptyBox.$2),
              ),
            ),
          if (found.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                found,
                style: EkbTypography.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: SabrColors.ink2,
                ),
              ),
            ),
          for (final (index, item) in shown.indexed)
            Padding(
              key: ValueKey('sabr-card-${item.id}'),
              padding: EdgeInsets.only(top: index == 0 ? 10 : 8),
              child: SabrRise(
                delay: Duration(milliseconds: 40 * (index % _Turn._pageSize)),
                child: _buildCard(turn, item),
              ),
            ),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SabrChip(
                  label: speech.showMore(
                    hidden < _Turn._pageSize ? hidden : _Turn._pageSize,
                  ),
                  selected: false,
                  onTap: () =>
                      setState(() => turn.visible += _Turn._pageSize),
                ),
              ),
            ),
          if (askType)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: SabrRise(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (turn.askAbove)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          speech.typeQuestion,
                          style: EkbTypography.inter(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: SabrColors.ink,
                          ),
                        ),
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final choice in speech.choices)
                          SabrChip(
                            label: choice.label,
                            selected: false,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _ask(
                                choice.message,
                                query: query.copyWith(
                                  housingType: () => choice.type,
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (chips.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: SabrRise(
                child: Wrap(spacing: 8, runSpacing: 8, children: chips),
              ),
            ),
        ],
      ],
    );
  }

  List<Widget> _chips(_Turn turn) {
    final speech = _speech;
    final query = turn.query;
    return [
      if (query.topic == SabrTopic.job) ...[
        SabrChip(
          label: speech.withHousing,
          selected: query.jobHousing,
          onTap: () =>
              _refine(turn, query.copyWith(jobHousing: !query.jobHousing)),
        ),
        SabrChip(
          label: speech.noExperience,
          selected: query.jobNoExperience,
          onTap: () => _refine(
            turn,
            query.copyWith(jobNoExperience: !query.jobNoExperience),
          ),
        ),
        SabrChip(
          label: speech.withMeals,
          selected: query.jobMeals,
          onTap: () => _refine(turn, query.copyWith(jobMeals: !query.jobMeals)),
        ),
      ],
      // По району отбирается только жильё. Если район пуст, другие районы
      // уже показаны.
      if (query.topic == SabrTopic.housing &&
          query.district != null &&
          !turn.results.districtEmpty &&
          identical(turn, _turns.last))
        SabrChip(
          label: speech.wholeCity,
          selected: false,
          onTap: () => _askWholeCity(query),
        ),
    ];
  }

  static String _capitalize(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

  Widget _buildCard(_Turn turn, SabrItem item) {
    final speech = _speech;
    final row = item.row;
    final query = turn.query;
    final district = query.district;
    final type = item.housingType;
    final created = row.createdAt;
    final city = row.city?.trim() ?? '';

    String? badge;
    if (district != null &&
        !turn.results.districtEmpty &&
        district.mentionedIn(item.text)) {
      badge = speech.inThisDistrict;
    } else if (created != null &&
        DateTime.now().difference(created) < const Duration(hours: 24)) {
      badge = speech.newBadge;
    }

    final title = row.title?.trim() ?? '';
    return SabrListingCard(
      title: title.isEmpty
          ? FFLocalizations.of(context).getText('srchttl1')
          : title,
      imageUrl: _imageOf(row),
      tag: query.topic == SabrTopic.housing && type != null
          ? _capitalize(speech.typeName(type))
          : null,
      priceLabel: item.price == null
          ? null
          : formatListingPriceLabel(context, item.price),
      address: city.isEmpty ? null : city,
      badge: badge,
      timeLabel: created == null ? null : formatListingShortDate(context, created),
      onTap: () => _openListing(item),
    );
  }

  Widget _buildComposer() {
    final hasText = _input.text.trim().isNotEmpty;
    final canSend = hasText && !_busy;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
              decoration: BoxDecoration(
                color: SabrColors.surface2,
                borderRadius: BorderRadius.circular(24),
              ),
              child: TextField(
                controller: _input,
                focusNode: _inputFocus,
                minLines: 1,
                maxLines: 5,
                maxLength: 300,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _submitInput(),
                cursorColor: SabrColors.send,
                style: EkbTypography.inter(
                  fontSize: 16,
                  height: 1.35,
                  color: SabrColors.ink,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  counterText: '',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  hintText: _t('Что ищете?', 'Эмне издейсиз?'),
                  hintStyle: EkbTypography.inter(
                    fontSize: 16,
                    height: 1.35,
                    color: SabrColors.muted,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Semantics(
            button: true,
            enabled: canSend,
            label: _t('Отправить', 'Жөнөтүү'),
            child: InkResponse(
              onTap: canSend
                  ? () {
                      HapticFeedback.lightImpact();
                      _submitInput();
                    }
                  : null,
              radius: 24,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: canSend ? SabrColors.send : SabrColors.sendIdle,
                ),
                child: Icon(
                  Icons.send_rounded,
                  size: 22,
                  color: canSend ? Colors.white : SabrColors.sendIdleIcon,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Этап ожидания: 0 — сразу, 1 — через 5 с, 2 — через 20 с.
class _Waiting extends StatefulWidget {
  const _Waiting({required this.builder});

  final Widget Function(BuildContext context, int stage) builder;

  @override
  State<_Waiting> createState() => _WaitingState();
}

class _WaitingState extends State<_Waiting> {
  int _stage = 0;
  late final List<Timer> _timers = [
    Timer(const Duration(seconds: 5), () => setState(() => _stage = 1)),
    Timer(const Duration(seconds: 20), () => setState(() => _stage = 2)),
  ];

  @override
  void initState() {
    super.initState();
    _timers; // late: запускаем сразу
  }

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _stage);
}

/// «Издеп жатам» и три точки, которые бегут как загрузка.
class _SearchLoadingText extends StatefulWidget {
  const _SearchLoadingText({required this.label, required this.style});

  final String label;
  final TextStyle style;

  @override
  State<_SearchLoadingText> createState() => _SearchLoadingTextState();
}

class _SearchLoadingTextState extends State<_SearchLoadingText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _dots = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _dots.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _dots,
      builder: (context, _) {
        final n = (_dots.value * 3).floor().clamp(0, 2) + 1;
        return Text('${widget.label}${'.' * n}', style: widget.style);
      },
    );
  }
}
