import '/auth/auth_feedback.dart';
import '/auth/supabase_auth/auth_util.dart';
import '/backend/category_utils.dart';
import '/backend/phone_utils.dart';
import '/backend/supabase/supabase.dart';
import '/components/sheet2_widget.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/flutter_flow/upload_data.dart';
import '/services/ekb_image_cache.dart';
import '/services/listing_photos.dart';
import '/theme/ekb_breakpoints.dart';
import '/theme/ekb_form_ui.dart';
import '/index.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'create_listing_page_copy_model.dart';
export 'create_listing_page_copy_model.dart';

/// Create / edit listing: photo first, then "what", price and contacts.
/// Inline errors after the first publish attempt, pinned publish button,
/// completion progress and a guard against losing unsaved input.
class CreateListingPageCopyWidget extends StatefulWidget {
  const CreateListingPageCopyWidget({
    super.key,
    this.editListingId,
  });

  static String routeName = 'CreateListingPageCopy';
  static String routePath = '/createListingPageCopy';

  final String? editListingId;

  @override
  State<CreateListingPageCopyWidget> createState() =>
      _CreateListingPageCopyWidgetState();
}

enum _Field { category, title, description, price, phone, city }

class _CreateListingPageCopyWidgetState
    extends State<CreateListingPageCopyWidget> {
  late CreateListingPageCopyModel _model;

  final _scrollController = ScrollController();
  final _categoryKey = GlobalKey<_ShakeBoxState>();
  final _fieldKeys = {
    for (final f in _Field.values)
      if (f != _Field.category) f: GlobalKey<EkbTextFieldState>(),
  };

  bool get _isEditing => widget.editListingId != null;
  bool _isLoadingListing = false;
  bool _publishing = false;
  // Inline errors appear only after the first publish attempt.
  bool _showErrors = false;
  // Set right before leaving after a successful save.
  bool _allowPop = false;
  String _savedSnapshot = '';

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => CreateListingPageCopyModel());

    _model.namefildTextController ??= TextEditingController();
    _model.namefildFocusNode ??= FocusNode();

    _model.opisanifildTextController ??= TextEditingController();
    _model.opisanifildFocusNode ??= FocusNode();

    _model.pricefildTextController ??= TextEditingController();
    _model.pricefildFocusNode ??= FocusNode();

    _model.numberfildTextController ??= TextEditingController();
    _model.numberfildFocusNode ??= FocusNode();

    _model.cityfildTextController ??= TextEditingController();
    _model.cityfildFocusNode ??= FocusNode();

    if (_isEditing) {
      _loadListingForEdit(widget.editListingId!);
    } else {
      FFAppState().valuecategoryshit = '';
      FFAppState().idcategorysheet = 0;
      // Номер из аккаунта: логин хранится как «<10 цифр>@app.com».
      final own = phoneDigits10(currentUserEmail.split('@').first);
      if (own.length == 10) {
        _model.numberfildTextController!.text = formatPhoneMask(own);
      }
      _savedSnapshot = _snapshot();
    }
  }

  Future<void> _loadListingForEdit(String id) async {
    setState(() => _isLoadingListing = true);
    try {
      final rows = await ListingsTable().querySingleRow(
        queryFn: (q) => q.eqOrNull('id', id),
      );
      final listing = rows.isNotEmpty ? rows.first : null;
      // Объявление удалено или не найдено — не открываем пустую форму
      // «Редактировать», «Сохранить» на ней ничего бы не сохранил.
      if (listing == null) throw StateError('listing $id not found');
      {
        _model.namefildTextController!.text = listing.title ?? '';
        _model.opisanifildTextController!.text = listing.description ?? '';
        _model.pricefildTextController!.text =
            listing.price != null && listing.price! > 0
                // Отбрасываем копейки (не округляем): иначе сохранение без
                // правки цены меняло её в базе на 1 ₽.
                ? _PriceInputFormatter.format(
                    listing.price!.truncateToDouble().toStringAsFixed(0))
                : '';
        _model.numberfildTextController!.text =
            formatPhoneMask(phoneDigits10(listing.phonnumber ?? ''));
        _model.cityfildTextController!.text = listing.city ?? '';
        _model.uploadedFileUrl_uploadData89k = listing.img ?? '';
        _extraPhotos
          ..clear()
          ..addAll(listingPhotoUrls(listing.img, listing.images).skip(1));
        FFAppState().valuecategoryshit = listing.categoryName ?? '';
        FFAppState().idcategorysheet = listing.categoryId ?? 0;
      }
    } catch (e) {
      debugPrint('Load listing failed: $e');
      if (!mounted) return;
      showAuthSnack(context, _t('cl2errload'));
      _allowPop = true;
      context.safePop();
      return;
    }
    _savedSnapshot = _snapshot();
    if (mounted) {
      safeSetState(() => _isLoadingListing = false);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _model.dispose();
    super.dispose();
  }

  // ---- values ------------------------------------------------------------

  String _t(String key) => FFLocalizations.of(context).getText(key);

  String get _title => _model.namefildTextController?.text.trim() ?? '';
  String get _description =>
      _model.opisanifildTextController?.text.trim() ?? '';
  String get _priceDigits => (_model.pricefildTextController?.text ?? '')
      .replaceAll(RegExp(r'\D'), '');
  String get _phone =>
      phoneDigits10(_model.numberfildTextController?.text ?? '');
  String get _city => _model.cityfildTextController?.text.trim() ?? '';
  String get _photoUrl => _model.uploadedFileUrl_uploadData89k;
  bool get _coverUploading => _model.isDataUploading_uploadData89k;

  /// Идёт загрузка обложки или дополнительного фото.
  bool get _uploading => _coverUploading || _uploadingExtra;

  /// Фото после обложки (до kMaxListingPhotos - 1), по порядку.
  final List<String> _extraPhotos = [];
  bool _uploadingExtra = false;

  String _snapshot() => [
        _title,
        _description,
        _priceDigits,
        _phone,
        _city,
        _photoUrl,
        _extraPhotos.join(','),
        FFAppState().idcategorysheet,
      ].join('\u0001');

  bool get _dirty => !_allowPop && _snapshot() != _savedSnapshot;

  /// Error key for [field], or null when it is filled correctly.
  String? _errorKey(_Field field) {
    switch (field) {
      case _Field.category:
        final id = FFAppState().idcategorysheet;
        if (id == 0 || FFAppState().valuecategoryshit.trim().isEmpty) {
          return 'clerrcat';
        }
        return kCategoriesRequiringSubcategory.contains(id) ? 'clerrsub' : null;
      case _Field.title:
        return _title.isEmpty ? 'clerrttl' : null;
      case _Field.description:
        return _description.isEmpty ? 'clerrdes' : null;
      case _Field.price:
        // Empty price is fine: it is shown as «Договорная».
        return _priceDigits.isNotEmpty && double.tryParse(_priceDigits) == null
            ? 'clerrprc'
            : null;
      case _Field.phone:
        return _phone.length != 10 ? 'clerrphn' : null;
      case _Field.city:
        return _city.isEmpty ? 'clerradr' : null;
    }
  }

  String? _errorFor(_Field field) {
    if (!_showErrors) return null;
    final key = _errorKey(field);
    return key == null ? null : _t(key);
  }

  bool get _formValid => _Field.values.every((f) => _errorKey(f) == null);

  void _refresh() => safeSetState(() {});

  // ---- actions -----------------------------------------------------------

  Future<void> _openCategorySheet() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await showModalBottomSheet(
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      enableDrag: false,
      context: context,
      builder: (context) {
        return Padding(
          padding: MediaQuery.viewInsetsOf(context),
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.65,
            child: const Sheet2Widget(),
          ),
        );
      },
    );
    safeSetState(() {});
  }

  /// Окно выбора фото уже открыто — защита от двойного нажатия.
  bool _picking = false;

  /// Выбор одного фото и загрузка в хранилище. Возвращает ссылку или null
  /// (отменили, ошибка — сообщение уже показано). [setBusy] включает
  /// спиннер на нужной плитке.
  Future<String?> _pickAndUpload(void Function(bool busy) setBusy) async {
    if (_uploading || _picking) return null;
    _picking = true;
    List<SelectedFile>? selectedMedia;
    try {
      selectedMedia = await selectMediaWithSourceBottomSheet(
        context: context,
        storageFolderPath: 'fotofile1',
        maxWidth: 1080.00,
        maxHeight: 1080.00,
        imageQuality: 78,
        allowPhoto: true,
      );
    } catch (e) {
      // Например, доступ к камере/галерее запрещён — раньше кнопка молчала.
      debugPrint('Photo pick failed: $e');
      if (mounted) showAuthSnack(context, _t('cl2pherr'));
      return null;
    } finally {
      _picking = false;
    }
    if (selectedMedia == null || selectedMedia.isEmpty || !mounted) {
      return null;
    }
    if (!selectedMedia
        .every((m) => validateFileFormat(m.storagePath, context))) {
      return null;
    }

    setBusy(true);
    try {
      // Без таймаута при зависшей сети фото «грузилось» вечно, а
      // «Опубликовать» оставалось заблокированным.
      final downloadUrls = await uploadSupabaseStorageFiles(
        bucketName: 'images',
        selectedFiles: selectedMedia,
      ).timeout(const Duration(seconds: 60));

      if (downloadUrls.length == selectedMedia.length &&
          downloadUrls.isNotEmpty) {
        HapticFeedback.lightImpact();
        return downloadUrls.first;
      }
      throw Exception('Upload returned no URL');
    } catch (e) {
      debugPrint('Photo upload failed: $e');
      if (mounted) showAuthSnack(context, _t('cl2pherr'));
      return null;
    } finally {
      setBusy(false);
    }
  }

  /// Обложка (первое фото): добавить или заменить.
  Future<void> _pickPhoto() async {
    final url = await _pickAndUpload((busy) =>
        safeSetState(() => _model.isDataUploading_uploadData89k = busy));
    if (url == null) return;
    safeSetState(() => _model.uploadedFileUrl_uploadData89k = url);
  }

  /// Ещё одно фото после обложки.
  Future<void> _addExtraPhoto() async {
    if (_extraPhotos.length >= kMaxListingPhotos - 1) return;
    final url =
        await _pickAndUpload((busy) => safeSetState(() => _uploadingExtra = busy));
    if (url == null) return;
    safeSetState(() {
      // Пока грузилось, обложку могли убрать — тогда это фото становится
      // обложкой, а не «невидимым» вторым.
      if (_photoUrl.isEmpty) {
        _model.uploadedFileUrl_uploadData89k = url;
      } else if (!_extraPhotos.contains(url) &&
          url != _photoUrl &&
          _extraPhotos.length < kMaxListingPhotos - 1) {
        _extraPhotos.add(url);
      }
    });
  }

  void _removeExtraPhoto(int index) {
    HapticFeedback.selectionClick();
    safeSetState(() => _extraPhotos.removeAt(index));
  }

  void _removePhoto() {
    HapticFeedback.selectionClick();
    safeSetState(() {
      // Убрали обложку — обложкой становится следующее фото.
      _model.uploadedFileUrl_uploadData89k =
          _extraPhotos.isEmpty ? '' : _extraPhotos.removeAt(0);
      _model.uploadedLocalFile_uploadData89k = const FFUploadedFile();
    });
  }

  /// Scrolls to the first invalid field and shakes it.
  void _pointAt(_Field field) {
    final key = field == _Field.category ? _categoryKey : _fieldKeys[field]!;
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        alignment: 0.2,
      );
    }
    if (field == _Field.category) {
      _categoryKey.currentState?.shake();
    } else {
      _fieldKeys[field]!.currentState?.shake();
    }
  }

  Future<void> _publish() async {
    if (_publishing) return;
    if (_uploading) {
      showAuthSnack(context, _t('clwaitph'));
      return;
    }
    final invalid = _Field.values.where((f) => _errorKey(f) != null);
    if (invalid.isNotEmpty) {
      safeSetState(() => _showErrors = true);
      _pointAt(invalid.first);
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    safeSetState(() => _publishing = true);

    String? newListingId;
    try {
      String? sellerName;
      try {
        final sellerRows = await UserTable()
            .querySingleRow(queryFn: (q) => q.eqOrNull('id', currentUserUid))
            .timeout(const Duration(seconds: 8));
        if (sellerRows.isNotEmpty) {
          sellerName = sellerRows.first.name;
        }
      } catch (e) {
        // Имя — необязательное поле: публикацию из-за него не срываем,
        // страница объявления догрузит имя сама.
        debugPrint('Seller name lookup failed: $e');
      }

      final data = {
        'title': _title,
        'description': _description,
        'price':
            _priceDigits.isEmpty ? 0.0 : (double.tryParse(_priceDigits) ?? 0.0),
        'city': _city,
        'category_id': FFAppState().idcategorysheet,
        'phonnumber': phoneToStorage(_phone),
        'category_name': FFAppState().valuecategoryshit,
        'img': _photoUrl,
        // Все фото по порядку — только когда в базе есть колонка images.
        if (kMultiPhotoEnabled)
          'images': listingPhotoUrls(_photoUrl, _extraPhotos),
        if (sellerName != null && sellerName.trim().isNotEmpty)
          'user_name': sellerName,
      };

      if (_isEditing) {
        await ListingsTable().update(
          data: data,
          matchingRows: (rows) => rows.eqOrNull('id', widget.editListingId),
        );
      } else {
        final created = await ListingsTable().insert({
          ...data,
          'user_id': currentUserUid,
        });
        newListingId = created.id;
      }
    } catch (e) {
      debugPrint('Save listing failed: $e');
      HapticFeedback.mediumImpact();
      if (mounted) {
        safeSetState(() => _publishing = false);
        showAuthSnack(context, _t('cl2errsave'));
      }
      return;
    }

    if (!mounted) return;
    HapticFeedback.lightImpact();
    _allowPop = true;

    if (_isEditing) {
      showAuthSnack(context, _t('cl2saved'), isError: false);
      context.safePop();
    } else if (newListingId == null || newListingId.isEmpty) {
      showAuthSnack(context, _t('cl2added'), isError: false);
      context.goNamed(DbddWidget.routeName);
    } else {
      // Экран «Объявление опубликовано». goNamed заменяет стек,
      // поэтому «назад» не вернёт к заполненной форме.
      context.goNamed(
        PublishedWidget.routeName,
        queryParameters: {
          'listingId': serializeParam(newListingId, ParamType.String),
          'title': serializeParam(_title, ParamType.String),
          'price': serializeParam(
            _priceDigits.isEmpty
                ? ''
                : formatListingPriceLabelFromText(context, _priceDigits),
            ParamType.String,
          ),
          'category': serializeParam(
              FFAppState().valuecategoryshit, ParamType.String),
        }.withoutNulls,
      );
    }
  }

  Future<bool> _confirmLeave() async {
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    final leave = await showAdaptiveDialog<bool>(
      context: context,
      builder: (context) {
        final stay = _t('cl2stay');
        final exit = _t('cl2leave');
        return AlertDialog.adaptive(
          title: Text(_t('cl2leavet')),
          content: Text(_t('cl2leaveb')),
          actions: isIOS
              ? [
                  CupertinoDialogAction(
                    isDefaultAction: true,
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(stay),
                  ),
                  CupertinoDialogAction(
                    isDestructiveAction: true,
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(exit),
                  ),
                ]
              : [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(stay),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: EkbFormColors.red,
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(exit),
                  ),
                ],
        );
      },
    );
    return leave ?? false;
  }

  bool _confirmingLeave = false;

  Future<void> _handleBack() async {
    // A second back press while the dialog is open must not stack another.
    if (_confirmingLeave) return;
    if (_dirty) {
      _confirmingLeave = true;
      final leave = await _confirmLeave();
      _confirmingLeave = false;
      if (!leave) return;
    }
    if (!mounted) return;
    _allowPop = true;
    context.safePop();
  }

  // ---- UI ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    context.watch<FFAppState>();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: PopScope(
        canPop: !_dirty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _handleBack();
        },
        child: GestureDetector(
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: Scaffold(
            backgroundColor: EkbFormColors.bg,
            body: SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: EkbBreakpoints.maxFormWidth,
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 20, 0),
                        child: Row(
                          children: [EkbBackButton(onTap: _handleBack)],
                        ),
                      ),
                      Expanded(
                        child: _isLoadingListing
                            ? const Center(
                                child: CircularProgressIndicator(
                                  valueColor: AlwaysStoppedAnimation(
                                    EkbFormColors.accent,
                                  ),
                                ),
                              )
                            : _form(),
                      ),
                      _footer(),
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

  Widget _form() {
    return SingleChildScrollView(
      controller: _scrollController,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading(),
          _section(_t('cl2sabout')),
          _ShakeBox(
            key: _categoryKey,
            child: _CategoryField(
              label: _t('cl2cat'),
              value: FFAppState().valuecategoryshit,
              hasError: _errorFor(_Field.category) != null,
              onTap: _openCategorySheet,
            ),
          ),
          EkbFieldMessage(error: _errorFor(_Field.category)),
          const SizedBox(height: 14),
          EkbTextField(
            key: _fieldKeys[_Field.title],
            controller: _model.namefildTextController!,
            focusNode: _model.namefildFocusNode!,
            label: _t('cl2ttl'),
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _model.opisanifildFocusNode?.requestFocus(),
            onChanged: (_) => _refresh(),
            // Ограничение только для новых: старые длинные тексты при
            // редактировании не обрезаем.
            inputFormatters:
                _isEditing ? null : [LengthLimitingTextInputFormatter(100)],
            helperText: _t('cl2ttlh'),
            errorText: _errorFor(_Field.title),
          ),
          const SizedBox(height: 14),
          EkbTextField(
            key: _fieldKeys[_Field.description],
            controller: _model.opisanifildTextController!,
            focusNode: _model.opisanifildFocusNode!,
            label: _t('cl2des'),
            textCapitalization: TextCapitalization.sentences,
            minLines: 4,
            maxLines: 10,
            onChanged: (_) => _refresh(),
            inputFormatters:
                _isEditing ? null : [LengthLimitingTextInputFormatter(3000)],
            helperText: _t('cl2desh'),
            errorText: _errorFor(_Field.description),
          ),
          _section(_t('cl2sprice')),
          EkbTextField(
            key: _fieldKeys[_Field.price],
            controller: _model.pricefildTextController!,
            focusNode: _model.pricefildFocusNode!,
            label: _t('cl2prc'),
            suffixText: '₽',
            keyboardType: TextInputType.number,
            inputFormatters: [_PriceInputFormatter()],
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _model.numberfildFocusNode?.requestFocus(),
            onChanged: (_) => _refresh(),
            helperText: _t('cl2prch'),
            errorText: _errorFor(_Field.price),
          ),
          _section(_t('cl2scont')),
          EkbTextField(
            key: _fieldKeys[_Field.phone],
            controller: _model.numberfildTextController!,
            focusNode: _model.numberfildFocusNode!,
            label: _t('cl2phn'),
            prefixText: '+7 ',
            keyboardType: TextInputType.phone,
            inputFormatters: [RuPhoneInputFormatter()],
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _model.cityfildFocusNode?.requestFocus(),
            onChanged: (_) => _refresh(),
            autofillHints: const [AutofillHints.telephoneNumberNational],
            helperText: _t('cl2phnh'),
            errorText: _errorFor(_Field.phone),
          ),
          const SizedBox(height: 14),
          EkbTextField(
            key: _fieldKeys[_Field.city],
            controller: _model.cityfildTextController!,
            focusNode: _model.cityfildFocusNode!,
            label: _t('cl2city'),
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            onChanged: (_) => _refresh(),
            autofillHints: const [AutofillHints.addressCity],
            errorText: _errorFor(_Field.city),
          ),
          _section(_t('cl2sphoto')),
          _PhotoCard(
            url: _photoUrl,
            uploading: _coverUploading,
            onPick: _pickPhoto,
            onRemove: _removePhoto,
            addLabel: _t('cl2phadd'),
            hint: _t('cl2phhint'),
            replaceLabel: _t('cl2phrep'),
            removeLabel: _t('cl2phdel'),
            loadingLabel: _t('clloading'),
          ),
          if (kMultiPhotoEnabled && _photoUrl.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ExtraPhotosRow(
              photos: _extraPhotos,
              uploading: _uploadingExtra,
              canAdd: _extraPhotos.length < kMaxListingPhotos - 1 &&
                  !_uploading,
              onAdd: _addExtraPhoto,
              onRemove: _removeExtraPhoto,
              label: FFLocalizations.of(context).getVariableText(
                ruText: 'Фото: ${_extraPhotos.length + 1} из $kMaxListingPhotos',
                kyText: 'Сүрөт: ${_extraPhotos.length + 1} / $kMaxListingPhotos',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _heading() {
    return Text(
      _t(_isEditing ? 'editlst01' : 'cl2title'),
      style: ekbText(
        28,
        weight: FontWeight.w700,
        height: 1.15,
        letterSpacing: -0.6,
      ),
    );
  }


  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 32, 4, 12),
      child: Text(
        title,
        style: ekbText(20, weight: FontWeight.w700, letterSpacing: -0.3),
      ),
    );
  }

  Widget _footer() {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: EkbFormColors.bg,
        border: Border(top: BorderSide(color: EkbFormColors.divider)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: EkbPrimaryButton(
          label: _t(_isEditing ? 'editlst02' : 'cl2pub'),
          ready: _formValid && !_uploading && !_isLoadingListing,
          loading: _publishing,
          onTap: _publish,
        ),
      ),
    );
  }
}

/// Wraps any widget so it can be shaken like an [EkbTextField].
class _ShakeBox extends StatefulWidget {
  const _ShakeBox({super.key, required this.child});

  final Widget child;

  @override
  State<_ShakeBox> createState() => _ShakeBoxState();
}

class _ShakeBoxState extends State<_ShakeBox>
    with SingleTickerProviderStateMixin, EkbShakeable {
  @override
  Widget build(BuildContext context) => buildShaking(widget.child);
}

/// Tappable "field" that opens the category sheet.
class _CategoryField extends StatelessWidget {
  const _CategoryField({
    required this.label,
    required this.value,
    required this.hasError,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool hasError;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final empty = value.trim().isEmpty;
    return Semantics(
      button: true,
      label: empty ? label : '$label: $value',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          decoration: ekbFieldDecoration(focused: false, hasError: hasError),
          child: Row(
            children: [
              Expanded(
                child: empty
                    ? Text(
                        label,
                        style: ekbText(16, color: EkbFormColors.text2),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            style: ekbText(
                              13,
                              weight: FontWeight.w500,
                              color: hasError
                                  ? EkbFormColors.red
                                  : EkbFormColors.text2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ekbText(17),
                          ),
                        ],
                      ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: EkbFormColors.text2,
                size: 26,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Фото после обложки: миниатюры с крестиком и плитка «+».
class _ExtraPhotosRow extends StatelessWidget {
  const _ExtraPhotosRow({
    required this.photos,
    required this.uploading,
    required this.canAdd,
    required this.onAdd,
    required this.onRemove,
    required this.label,
  });

  final List<String> photos;
  final bool uploading;
  final bool canAdd;
  final VoidCallback onAdd;
  final void Function(int index) onRemove;
  final String label;

  static const _size = 76.0;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: EkbFormColors.text2,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < photos.length; i++) _thumb(photos[i], i),
            if (uploading)
              _tile(
                child: const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: EkbFormColors.accent,
                  ),
                ),
              )
            else if (canAdd)
              Semantics(
                button: true,
                label: label,
                child: _tile(
                  onTap: onAdd,
                  child: const Icon(
                    Icons.add_photo_alternate_outlined,
                    color: EkbFormColors.accent,
                    size: 28,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _tile({required Widget child, VoidCallback? onTap}) => Material(
        color: EkbFormColors.fill,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: _size,
            height: _size,
            child: Center(child: child),
          ),
        ),
      );

  Widget _thumb(String url, int index) => SizedBox(
        width: _size,
        height: _size,
        child: Stack(
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: CachedNetworkImage(
                  imageUrl: url,
                  cacheManager: EkbImageCacheManager.instance,
                  fit: BoxFit.cover,
                  placeholder: (_, __) =>
                      Container(color: EkbFormColors.fill),
                  errorWidget: (_, __, ___) =>
                      Container(color: EkbFormColors.fill),
                ),
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                onTap: () => onRemove(index),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                    color: Color(0x99000000),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

/// Large photo slot: empty prompt, upload progress, or the photo itself
/// with "replace" and "remove" controls.
class _PhotoCard extends StatelessWidget {
  const _PhotoCard({
    required this.url,
    required this.uploading,
    required this.onPick,
    required this.onRemove,
    required this.addLabel,
    required this.hint,
    required this.replaceLabel,
    required this.removeLabel,
    required this.loadingLabel,
  });

  final String url;
  final bool uploading;
  final VoidCallback onPick;
  final VoidCallback onRemove;
  final String addLabel;
  final String hint;
  final String replaceLabel;
  final String removeLabel;
  final String loadingLabel;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    final hasPhoto = url.isNotEmpty;

    return ClipRRect(
      borderRadius: radius,
      child: Material(
        color: EkbFormColors.fill,
        // The photo keeps a 4:3 frame; the empty prompt only has a minimum
        // height and grows with large system text instead of overflowing.
        child: hasPhoto
            ? AspectRatio(aspectRatio: 4 / 3, child: _photo())
            : _empty(),
      ),
    );
  }

  Widget _empty() {
    return InkWell(
      onTap: uploading ? null : onPick,
      child: Container(
        constraints: const BoxConstraints(minHeight: 200),
        padding: const EdgeInsets.all(20),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: uploading
                  ? const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.6,
                        valueColor:
                            AlwaysStoppedAnimation(EkbFormColors.accent),
                      ),
                    )
                  : const Icon(
                      Icons.add_a_photo_outlined,
                      color: EkbFormColors.accent,
                      size: 28,
                    ),
            ),
            const SizedBox(height: 14),
            Text(
              uploading ? loadingLabel : addLabel,
              textAlign: TextAlign.center,
              style: ekbText(17, weight: FontWeight.w600),
            ),
            if (!uploading) ...[
              const SizedBox(height: 4),
              Text(
                hint,
                textAlign: TextAlign.center,
                style: ekbText(14, color: EkbFormColors.text2),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _photo() {
    return Stack(
      fit: StackFit.expand,
      children: [
        CachedNetworkImage(
          imageUrl: url,
          cacheManager: EkbImageCacheManager.instance,
          fit: BoxFit.cover,
          memCacheWidth: 1080,
          fadeInDuration: const Duration(milliseconds: 200),
        ),
        // Soft shade so the controls stay readable on light photos.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.center,
              end: Alignment.bottomCenter,
              colors: [Color(0x00000000), Color(0x59000000)],
            ),
          ),
        ),
        if (uploading)
          const ColoredBox(
            color: Color(0x66000000),
            child: Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation(Colors.white),
              ),
            ),
          )
        else
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: Row(
              children: [
                _PhotoAction(
                  icon: Icons.photo_library_outlined,
                  label: replaceLabel,
                  onTap: onPick,
                ),
                const Spacer(),
                _PhotoAction(
                  icon: Icons.delete_outline_rounded,
                  tooltip: removeLabel,
                  onTap: onRemove,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PhotoAction extends StatelessWidget {
  const _PhotoAction({
    required this.icon,
    required this.onTap,
    this.label,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? label;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: const Color(0xCC111111),
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: label == null ? 11 : 14,
            vertical: 10,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 20),
              if (label != null) ...[
                const SizedBox(width: 6),
                Text(
                  label!,
                  style: ekbText(
                    15,
                    weight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }
}

/// Digits only, grouped by thousands: «12500» → «12 500».
class _PriceInputFormatter extends TextInputFormatter {
  static const _maxDigits = 10;

  static String format(String digits) {
    final b = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) b.write(' ');
      b.write(digits[i]);
    }
    return b.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Цена — только целые рубли. При вставке «1500.50» / «1500,5» копейки
    // отбрасываем (раньше выходило 150050). «1.500.000» остаётся 1500000.
    final noKopecks =
        newValue.text.replaceAll(RegExp(r'[.,]\d{1,2}(?!\d)'), '');
    if (noKopecks != newValue.text) {
      newValue = TextEditingValue(
        text: noKopecks,
        selection: TextSelection.collapsed(offset: noKopecks.length),
      );
    }
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    digits = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (digits.length > _maxDigits) return oldValue;

    // Keep the caret after the same digit it was after.
    final caret = newValue.selection.end.clamp(0, newValue.text.length);
    final digitsBefore =
        newValue.text.substring(0, caret).replaceAll(RegExp(r'\D'), '').length;
    final formatted = format(digits);
    var offset = 0;
    var seen = 0;
    while (offset < formatted.length && seen < digitsBefore) {
      if (formatted[offset] != ' ') seen++;
      offset++;
    }
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}
