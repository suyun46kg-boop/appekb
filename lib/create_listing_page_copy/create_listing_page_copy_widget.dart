import 'dart:async';
import 'dart:io' show File;

import '/auth/auth_feedback.dart';
import '/auth/supabase_auth/auth_util.dart';
import '/backend/category_utils.dart';
import '/backend/phone_utils.dart';
import '/backend/supabase/supabase.dart';
import '/components/sheet2_widget.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/flutter_flow/upload_data.dart';
import '/services/analytics_service.dart';
import '/services/ekb_image_cache.dart';
import '/services/listing_photos.dart';
import '/services/listing_video.dart';
import '/services/listing_video_compress.dart';
import '/theme/ekb_breakpoints.dart';
import '/theme/ekb_form_ui.dart';
import '/index.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:provider/provider.dart';
import 'create_listing_page_copy_model.dart';
export 'create_listing_page_copy_model.dart';

/// Create / edit listing: what, price, contacts, then photos.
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

  /// Объявление создано — уход со страницы уже не «бросил форму».
  bool _created = false;
  bool _triedToPublish = false;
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

    CategoryParents.ensureLoaded();

    if (currentUserUid.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.goNamed(RegistrasiaWidget.routeName);
      });
      return;
    }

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
      AnalyticsService.track('listing_create_start');
    }
  }

  Future<void> _loadListingForEdit(String id) async {
    setState(() => _isLoadingListing = true);
    try {
      final rows = await ListingsTable()
          .querySingleRow(queryFn: (q) => q.eqOrNull('id', id))
          .timeout(const Duration(seconds: 15));
      final listing = rows.isNotEmpty ? rows.first : null;
      // Объявление удалено или не найдено — не открываем пустую форму
      // «Редактировать», «Сохранить» на ней ничего бы не сохранил.
      if (listing == null) throw StateError('listing $id not found');
      if ((listing.userId ?? '') != currentUserUid) {
        throw StateError('listing $id is not owned by current user');
      }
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
        _photos
          ..clear()
          ..addAll(
            listingPhotoUrls(listing.img, listing.images).map(
              (url) => _ListingPhoto.remote(url),
            ),
          );
        final videoUrl = listingVideoUrl(listing.video);
        _originalVideoUrl = videoUrl;
        _video = videoUrl.isEmpty
            ? null
            : _ListingVideo.remote(
                videoUrl,
                // Кадр есть, только если он и стоит обложкой.
                posterUrl: isListingVideoPoster(listing.img)
                    ? listingVideoPosterUrl(videoUrl)
                    : '',
              );
        FFAppState().valuecategoryshit = listing.categoryName ?? '';
        FFAppState().idcategorysheet = listing.categoryId ?? 0;
        await CategoryParents.ensureLoadedAsync();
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
    if (!_isEditing && !_created) _trackExit();
    _scrollController.dispose();
    _model.dispose();
    super.dispose();
  }

  // ---- analytics ---------------------------------------------------------

  void _trackError(String step, String reason) {
    if (_isEditing) return;
    AnalyticsService.track('listing_create_error', {
      'step': step,
      'reason': reason,
      'category_id': FFAppState().idcategorysheet,
    });
  }

  /// Ушёл без публикации: что осталось незаполненным.
  void _trackExit() {
    final missing = _Field.values.where((f) => _errorKey(f) != null).toList();
    AnalyticsService.track('listing_create_exit', {
      'first_missing': missing.isEmpty ? 'none' : missing.first.name,
      'missing': missing.map((f) => f.name).join(','),
      'photos': _photos.length,
      'tried': _triedToPublish,
      'publishing': _publishing,
      'logged_in': currentUserUid.isNotEmpty,
    });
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

  /// Все фото по порядку. Первое — обложка. Пока файл едет на сервер,
  /// в плитке уже лежит локальный снимок.
  final List<_ListingPhoto> _photos = [];

  /// Одно видео (только категория Авто). null — нет видео.
  _ListingVideo? _video;

  /// Видео, которое уже лежит в объявлении. Удаляем с сервера только после
  /// успешного сохранения, иначе «назад без сохранения» оставит битую ссылку.
  String _originalVideoUrl = '';

  static const _kAutoRootCategoryId = 1;

  int get _maxPhotos => kMultiPhotoEnabled ? kMaxListingPhotos : 1;

  bool get _allowsVideo {
    if (!kListingVideoEnabled) return false;
    final id = FFAppState().idcategorysheet;
    if (id == 0) return false;
    if (id == _kAutoRootCategoryId) return true;
    return CategoryParents.rootOf(id) == _kAutoRootCategoryId;
  }

  bool get _uploading =>
      _photos.any((photo) => photo.uploading) || (_video?.uploading ?? false);

  List<String> get _readyPhotoUrls => [
        for (final photo in _photos)
          if (photo.url.isNotEmpty) photo.url,
      ];

  String? get _readyVideoUrl {
    final video = _video;
    if (video == null || video.url.isEmpty) return null;
    return video.url;
  }

  String _snapshot() => [
        _title,
        _description,
        _priceDigits,
        _phone,
        _city,
        _photos.map((photo) => photo.url.isNotEmpty ? photo.url : 'local').join(','),
        _video == null
            ? ''
            : (_video!.url.isNotEmpty ? _video!.url : 'local'),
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
    await CategoryParents.ensureLoadedAsync();
    if (!mounted) return;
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
    // Вне Авто видео не храним.
    if (!_allowsVideo && _video != null) {
      _video = null;
    }
    safeSetState(() {});
  }

  /// Окно выбора фото уже открыто — защита от двойного нажатия.
  bool _picking = false;

  /// Галерея открывается сразу и берёт сразу несколько фото, сколько ещё
  /// влезает. Камера — один снимок, без промежуточного окна «откуда брать».
  Future<void> _addPhotos({required bool camera}) async {
    if (_picking) return;
    final room = _maxPhotos - _photos.length;
    if (room <= 0) return;
    _picking = true;
    List<SelectedFile>? selected;
    try {
      final several = !camera && room >= 2;
      selected = await selectMedia(
        storageFolderPath: 'fotofile1',
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 78,
        mediaSource: camera ? MediaSource.camera : MediaSource.photoGallery,
        multiImage: several,
        limit: several ? room : null,
      );
    } catch (e) {
      debugPrint('Photo pick failed: $e');
      if (mounted) showAuthSnack(context, _t('cl2pherr'));
      return;
    } finally {
      _picking = false;
    }
    if (selected == null || selected.isEmpty || !mounted) return;

    final roomNow = _maxPhotos - _photos.length;
    final accepted = <SelectedFile>[];
    for (final file in selected) {
      if (accepted.length >= roomNow) break;
      final path = file.storagePath.isNotEmpty
          ? file.storagePath
          : file.originalFilename;
      if (file.bytes.isEmpty || !fileFormatAllowed(path)) continue;
      accepted.add(file);
    }
    if (accepted.isEmpty) {
      validateFileFormat(selected.first.storagePath, context);
      return;
    }

    final slots = [
      for (final file in accepted) _ListingPhoto.pending(file.bytes),
    ];
    safeSetState(() => _photos.addAll(slots));
    HapticFeedback.lightImpact();

    final results = await Future.wait([
      for (var i = 0; i < slots.length; i++) _uploadPhoto(slots[i], accepted[i]),
    ]);
    if (results.contains(false) && mounted) {
      showAuthSnack(context, _t('cl2pherr'));
    }
  }

  /// true — фото на месте или его уже убрали. false — загрузка не удалась.
  Future<bool> _uploadPhoto(_ListingPhoto slot, SelectedFile file) async {
    try {
      final urls = await uploadSupabaseStorageFiles(
        bucketName: 'images',
        selectedFiles: [file],
      ).timeout(const Duration(seconds: 60));
      if (!mounted || !_photos.contains(slot)) return true;
      if (urls.isEmpty) throw Exception('Upload returned no URL');
      safeSetState(() {
        slot.url = urls.first;
        slot.uploading = false;
      });
      return true;
    } catch (e) {
      debugPrint('Photo upload failed: $e');
      _trackError('photo', AnalyticsService.errorReason(e));
      if (mounted) safeSetState(() => _photos.remove(slot));
      return false;
    }
  }

  void _removePhotoAt(int index) {
    HapticFeedback.selectionClick();
    safeSetState(() => _photos.removeAt(index));
  }

  void _makeCover(int index) {
    if (index <= 0 || index >= _photos.length) return;
    HapticFeedback.selectionClick();
    safeSetState(() {
      final photo = _photos.removeAt(index);
      _photos.insert(0, photo);
    });
  }

  bool _pickingVideo = false;

  Future<void> _addVideo() async {
    if (!_allowsVideo || _pickingVideo) return;
    _pickingVideo = true;
    List<SelectedFile>? selected;
    try {
      selected = await selectMedia(
        storageFolderPath: 'fotofile1',
        mediaSource: MediaSource.videoGallery,
        isVideo: true,
        maxDuration: kMaxListingVideoDuration,
      );
    } catch (e) {
      debugPrint('Video pick failed: $e');
      if (mounted) showAuthSnack(context, _t('cl2viderr'));
      return;
    } finally {
      _pickingVideo = false;
    }
    if (selected == null || selected.isEmpty || !mounted) return;

    final file = selected.first;
    final path = file.originalFilename.isNotEmpty
        ? file.originalFilename
        : (file.filePath ?? file.storagePath);
    if (file.sizeInBytes <= 0 || !fileFormatAllowed(path)) {
      validateFileFormat(path, context);
      return;
    }
    if (file.sizeInBytes > kMaxListingVideoSourceBytes) {
      showAuthSnack(context, _t('cl2vidbig'));
      return;
    }
    final localPath = file.filePath ?? '';
    if (localPath.isNotEmpty) {
      final duration = await videoFileDuration(localPath);
      if (!mounted) return;
      if (duration != null && duration > kMaxListingVideoDuration) {
        showAuthSnack(context, _t('cl2vidlong'));
        return;
      }
    }

    final previousUrl = _video?.url ?? '';
    final slot = _ListingVideo.pending(file);
    safeSetState(() => _video = slot);
    HapticFeedback.lightImpact();

    final ready = await compressListingVideo(file);
    if (!mounted || _video != slot) return;
    if (ready == null || ready.sizeInBytes > kMaxListingVideoBytes) {
      safeSetState(() => _video = null);
      showAuthSnack(
        context,
        ready == null ? _t('cl2viderr') : _t('cl2vidbig'),
      );
      return;
    }
    slot.pendingFile = ready;

    final ok = await _uploadVideo(slot, ready);
    if (ok &&
        previousUrl.isNotEmpty &&
        previousUrl != _originalVideoUrl &&
        previousUrl != slot.url) {
      unawaited(_deleteStoredVideo(previousUrl));
    }
    if (!ok && mounted) showAuthSnack(context, _t('cl2viderr'));
  }

  /// Кадр из видео рядом с роликом. Не вышло — обложкой останется фото.
  Future<String> _uploadVideoPoster(SelectedFile file) async {
    final bytes = await listingVideoPosterBytes(file);
    if (bytes == null) return '';
    try {
      return await uploadSupabaseStorageFile(
        bucketName: 'images',
        selectedFile: SelectedFile(
          storagePath: '${file.storagePath}.jpg',
          bytes: bytes,
        ),
      ).timeout(const Duration(seconds: 30));
    } catch (e) {
      debugPrint('Video poster upload failed: $e');
      return '';
    }
  }

  Future<bool> _uploadVideo(_ListingVideo slot, SelectedFile file) async {
    try {
      final (urls, posterUrl) = await (
        uploadSupabaseStorageFiles(
          bucketName: 'images',
          selectedFiles: [file],
        ).timeout(const Duration(seconds: 120)),
        _uploadVideoPoster(file),
      ).wait;
      if (!mounted || _video != slot) return true;
      if (urls.isEmpty) throw Exception('Upload returned no URL');
      safeSetState(() {
        slot.url = urls.first;
        slot.posterUrl = posterUrl;
        slot.uploading = false;
      });
      return true;
    } catch (e) {
      debugPrint('Video upload failed: $e');
      _trackError('video', AnalyticsService.errorReason(e));
      if (mounted && _video == slot) {
        safeSetState(() {
          slot.uploading = false;
          slot.failed = true;
        });
      }
      return false;
    }
  }

  Future<void> _retryVideo() async {
    final slot = _video;
    final file = slot?.pendingFile;
    if (slot == null || file == null || slot.uploading) return;
    safeSetState(() {
      slot.uploading = true;
      slot.failed = false;
    });
    final ok = await _uploadVideo(slot, file);
    if (!ok && mounted) showAuthSnack(context, _t('cl2viderr'));
  }

  void _removeVideo() {
    final current = _video;
    if (current == null) return;
    HapticFeedback.selectionClick();
    safeSetState(() => _video = null);
    if (current.uploading) {
      unawaited(cancelListingVideoCompress());
    }
    if (current.url.isNotEmpty && current.url != _originalVideoUrl) {
      unawaited(_deleteStoredVideo(current.url));
    }
  }

  Future<void> _deleteStoredVideo(String url) async {
    try {
      await deleteSupabaseFileFromPublicUrl(url);
      await deleteSupabaseFileFromPublicUrl(listingVideoPosterUrl(url));
    } catch (e) {
      debugPrint('Video file delete failed: $e');
    }
  }

  Future<void> _deleteReplacedOriginalVideo() async {
    final original = _originalVideoUrl;
    if (original.isEmpty) return;
    final kept = _readyVideoUrl ?? '';
    if (kept == original) return;
    await _deleteStoredVideo(original);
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
    _triedToPublish = true;
    if (currentUserUid.isEmpty) {
      _trackError('login', 'required');
      context.pushNamed(RegistrasiaWidget.routeName);
      return;
    }
    if (_uploading) {
      showAuthSnack(
        context,
        _t((_video?.uploading ?? false) ? 'clwaitvid' : 'clwaitph'),
      );
      return;
    }
    if (_video?.failed ?? false) {
      showAuthSnack(context, _t('cl2viderr'));
      return;
    }
    final invalid = _Field.values.where((f) => _errorKey(f) != null);
    if (invalid.isNotEmpty) {
      _trackError('form', invalid.map((f) => f.name).join(','));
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

      final photoUrls = listingPhotoUrls(null, _readyPhotoUrls);
      // Видео идёт первым: обложка в карточках — кадр из него.
      final posterUrl = _allowsVideo && _readyVideoUrl != null
          ? _video?.posterUrl ?? ''
          : '';
      final data = {
        'title': _title,
        'description': _description,
        'price':
            _priceDigits.isEmpty ? 0.0 : (double.tryParse(_priceDigits) ?? 0.0),
        'city': _city,
        'category_id': FFAppState().idcategorysheet,
        'phonnumber': phoneToStorage(_phone),
        'category_name': FFAppState().valuecategoryshit,
        'img': posterUrl.isNotEmpty
            ? posterUrl
            : (photoUrls.isEmpty ? '' : photoUrls.first),
        // Все фото по порядку — только когда в базе есть колонка images.
        if (kMultiPhotoEnabled)
          'images': photoUrls,
        // Видео только для Авто; иначе сбрасываем (смена категории).
        if (kListingVideoEnabled)
          'video': _allowsVideo ? (_readyVideoUrl ?? '') : '',
        if (sellerName != null && sellerName.trim().isNotEmpty)
          'user_name': sellerName,
      };

      // Без таймаута на зависшей сети кнопка крутилась бесконечно.
      const saveTimeout = Duration(seconds: 25);
      if (_isEditing) {
        final updated = await ListingsTable()
            .update(
              data: data,
              matchingRows: (rows) => rows
                  .eqOrNull('id', widget.editListingId)
                  .eqOrNull('user_id', currentUserUid),
              returnRows: true,
            )
            .timeout(saveTimeout);
        if (updated.isEmpty) {
          throw StateError('listing ${widget.editListingId} was not updated');
        }
        // Триггер listings_sync_images при смене одного img ставит его в
        // images вместо первого фото — возвращаем настоящий список. Запрос
        // без img триггер не запускает.
        if (kMultiPhotoEnabled &&
            !listEquals(updated.first.images, photoUrls)) {
          await ListingsTable()
              .update(
                data: {'images': photoUrls},
                matchingRows: (rows) => rows
                    .eqOrNull('id', widget.editListingId)
                    .eqOrNull('user_id', currentUserUid),
              )
              .timeout(saveTimeout);
        }
      } else {
        final created = await ListingsTable().insert({
          ...data,
          'user_id': currentUserUid,
        }).timeout(saveTimeout);
        newListingId = created.id;
        _created = true;
        AnalyticsService.track('listing_create_success', {
          if (newListingId != null && newListingId.isNotEmpty)
            'listing_id': newListingId,
          'category_id': FFAppState().idcategorysheet,
        });
      }
    } catch (e) {
      debugPrint('Save listing failed: $e');
      _trackError('save', AnalyticsService.errorReason(e));
      HapticFeedback.mediumImpact();
      if (mounted) {
        safeSetState(() => _publishing = false);
        // По таймауту запрос мог всё же дойти до сервера — предупреждаем,
        // чтобы повторное нажатие не создало дубль.
        showAuthSnack(
            context, _t(e is TimeoutException ? 'cl2errslow' : 'cl2errsave'));
      }
      return;
    }

    if (!mounted) return;
    unawaited(_deleteReplacedOriginalVideo());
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
          'categoryId':
              serializeParam(FFAppState().idcategorysheet, ParamType.int),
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
          _photosEditor(),
          if (_allowsVideo) ...[
            _section(_t('cl2svideo')),
            _videoEditor(),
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


  Widget _photosEditor() {
    final l10n = FFLocalizations.of(context);
    final count = _photos.length;
    return _PhotosEditor(
      photos: _photos,
      canAdd: count < _maxPhotos && !_picking,
      addLabel: _t('cl2phadd'),
      hint: _t('cl2phhint'),
      galleryLabel: _t('cl2phgal'),
      cameraLabel: _t('cl2phcam'),
      coverLabel: _t('cl2phcover'),
      removeLabel: _t('cl2phdel'),
      reorderHint: count > 1 ? _t('cl2phfirst') : null,
      countLabel: count == 0
          ? null
          : l10n.getVariableText(
              ruText: '$count из $_maxPhotos',
              kyText: '$count / $_maxPhotos',
            ),
      onGallery: () => _addPhotos(camera: false),
      onCamera: () => _addPhotos(camera: true),
      onRemove: _removePhotoAt,
      onMakeCover: _makeCover,
    );
  }

  Widget _videoEditor() {
    return _VideoEditor(
      video: _video,
      canAdd: !_pickingVideo && !(_video?.uploading ?? false),
      addLabel: _t('cl2vidadd'),
      hint: _t('cl2vidhint'),
      replaceLabel: _t('cl2vidrep'),
      removeLabel: _t('cl2viddel'),
      uploadingLabel: _t('cl2vidup'),
      retryLabel: _t('cl2vidretry'),
      onAdd: _addVideo,
      onRemove: _removeVideo,
      onRetry: _retryVideo,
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

/// Одно фото объявления: сразу видно локально, ссылка появляется после загрузки.
class _ListingPhoto {
  _ListingPhoto.remote(this.url)
      : bytes = null,
        uploading = false;

  _ListingPhoto.pending(Uint8List this.bytes)
      : url = '',
        uploading = true;

  String url;
  Uint8List? bytes;
  bool uploading;
}

/// Одно видео объявления (категория Авто).
class _ListingVideo {
  _ListingVideo.remote(this.url, {this.posterUrl = ''})
      : pendingFile = null,
        uploading = false,
        failed = false;

  _ListingVideo.pending(SelectedFile file)
      : url = '',
        posterUrl = '',
        pendingFile = file,
        uploading = true,
        failed = false;

  String url;

  /// Кадр из видео для карточек. Пусто — кадр сделать не удалось.
  String posterUrl;
  SelectedFile? pendingFile;
  bool uploading;
  bool failed;
}

/// Слот одного видео: пустое состояние или превью с удалением/заменой.
class _VideoEditor extends StatelessWidget {
  const _VideoEditor({
    required this.video,
    required this.canAdd,
    required this.addLabel,
    required this.hint,
    required this.replaceLabel,
    required this.removeLabel,
    required this.uploadingLabel,
    required this.retryLabel,
    required this.onAdd,
    required this.onRemove,
    required this.onRetry,
  });

  final _ListingVideo? video;
  final bool canAdd;
  final String addLabel;
  final String hint;
  final String replaceLabel;
  final String removeLabel;
  final String uploadingLabel;
  final String retryLabel;
  final VoidCallback onAdd;
  final VoidCallback onRemove;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final current = video;
    if (current == null) {
      return Material(
        color: EkbFormColors.fill,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 16),
          child: Column(
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.videocam_outlined,
                  color: EkbFormColors.accent,
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                addLabel,
                textAlign: TextAlign.center,
                style: ekbText(17, weight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                hint,
                textAlign: TextAlign.center,
                style: ekbText(14, color: EkbFormColors.text2),
              ),
              const SizedBox(height: 16),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: canAdd ? onAdd : null,
                  borderRadius: BorderRadius.circular(14),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.video_library_outlined,
                            color: EkbFormColors.accent,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            addLabel,
                            style: ekbText(15, weight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Material(
      color: EkbFormColors.fill,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 72,
                height: 72,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _VideoThumb(video: current),
                    if (current.uploading)
                      const ColoredBox(
                        color: Color(0x88000000),
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor:
                                  AlwaysStoppedAnimation(Colors.white),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    current.uploading
                        ? uploadingLabel
                        : (current.failed ? retryLabel : addLabel),
                    style: ekbText(15, weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hint,
                    style: ekbText(13, color: EkbFormColors.text2),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (!current.uploading && current.failed)
                        TextButton(
                          onPressed: onRetry,
                          style: TextButton.styleFrom(
                            foregroundColor: EkbFormColors.accent,
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            retryLabel,
                            style: ekbText(14, weight: FontWeight.w600),
                          ),
                        ),
                      if (!current.uploading && current.failed)
                        const SizedBox(width: 16),
                      if (!current.uploading && !current.failed)
                        TextButton(
                          onPressed: canAdd ? onAdd : null,
                          style: TextButton.styleFrom(
                            foregroundColor: EkbFormColors.accent,
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            replaceLabel,
                            style: ekbText(14, weight: FontWeight.w600),
                          ),
                        ),
                      if (!current.uploading) const SizedBox(width: 16),
                      TextButton(
                        onPressed: onRemove,
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFB42318),
                          padding: EdgeInsets.zero,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          removeLabel,
                          style: ekbText(14, weight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Кадр из выбранного ролика в форме объявления.
class _VideoThumb extends StatefulWidget {
  const _VideoThumb({required this.video});

  final _ListingVideo video;

  @override
  State<_VideoThumb> createState() => _VideoThumbState();
}

class _VideoThumbState extends State<_VideoThumb> {
  VideoPlayerController? _controller;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(covariant _VideoThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.video.url != widget.video.url ||
        oldWidget.video.pendingFile?.filePath !=
            widget.video.pendingFile?.filePath) {
      _controller?.dispose();
      _controller = null;
      _open();
    }
  }

  Future<void> _open() async {
    final video = widget.video;
    VideoPlayerController? controller;
    final local = video.pendingFile?.filePath ?? '';
    if (video.url.isNotEmpty) {
      controller = VideoPlayerController.networkUrl(Uri.parse(video.url));
    } else if (!kIsWeb && local.isNotEmpty) {
      controller = VideoPlayerController.file(File(local));
    }
    if (controller == null) return;
    try {
      await controller.initialize();
      await controller.setVolume(0);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (_) {
      await controller.dispose();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const ColoredBox(
        color: Color(0xFF111111),
        child: Center(
          child: Icon(
            Icons.play_circle_outline_rounded,
            color: Colors.white,
            size: 36,
          ),
        ),
      );
    }
    return ColoredBox(
      color: Colors.black,
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: controller.value.size.width,
          height: controller.value.size.height,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }
}

/// Пустое место — две кнопки (галерея сразу на несколько фото, камера).
/// Когда фото уже есть — лента плиток, первое с пометкой «обложка».
class _PhotosEditor extends StatelessWidget {
  const _PhotosEditor({
    required this.photos,
    required this.canAdd,
    required this.addLabel,
    required this.hint,
    required this.galleryLabel,
    required this.cameraLabel,
    required this.coverLabel,
    required this.removeLabel,
    required this.reorderHint,
    required this.countLabel,
    required this.onGallery,
    required this.onCamera,
    required this.onRemove,
    required this.onMakeCover,
  });

  final List<_ListingPhoto> photos;
  final bool canAdd;
  final String addLabel;
  final String hint;
  final String galleryLabel;
  final String cameraLabel;
  final String coverLabel;
  final String removeLabel;
  final String? reorderHint;
  final String? countLabel;
  final VoidCallback onGallery;
  final VoidCallback onCamera;
  final void Function(int index) onRemove;
  final void Function(int index) onMakeCover;

  static const _tile = 104.0;

  @override
  Widget build(BuildContext context) {
    if (photos.isEmpty) return _empty();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (countLabel != null)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              countLabel!,
              style: ekbText(13, weight: FontWeight.w500, color: EkbFormColors.text2),
            ),
          ),
        SizedBox(
          height: _tile,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (var i = 0; i < photos.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _thumb(i),
              ],
              if (canAdd) ...[
                const SizedBox(width: 8),
                _addTile(
                  icon: Icons.photo_library_outlined,
                  label: galleryLabel,
                  onTap: onGallery,
                ),
                const SizedBox(width: 8),
                _addTile(
                  icon: Icons.photo_camera_outlined,
                  label: cameraLabel,
                  onTap: onCamera,
                ),
              ],
            ],
          ),
        ),
        if (reorderHint != null) ...[
          const SizedBox(height: 8),
          Text(
            reorderHint!,
            style: ekbText(13, color: EkbFormColors.text2),
          ),
        ],
      ],
    );
  }

  Widget _empty() {
    return Material(
      color: EkbFormColors.fill,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 16),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.add_a_photo_outlined,
                color: EkbFormColors.accent,
                size: 28,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              addLabel,
              textAlign: TextAlign.center,
              style: ekbText(17, weight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: ekbText(14, color: EkbFormColors.text2),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _sourceButton(
                    icon: Icons.photo_library_outlined,
                    label: galleryLabel,
                    onTap: onGallery,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _sourceButton(
                    icon: Icons.photo_camera_outlined,
                    label: cameraLabel,
                    onTap: onCamera,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sourceButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: EkbFormColors.accent, size: 22),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ekbText(15, weight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _addTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: EkbFormColors.fill,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            width: _tile,
            height: _tile,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: EkbFormColors.accent, size: 28),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: ekbText(12, weight: FontWeight.w600, color: EkbFormColors.text2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _thumb(int index) {
    final photo = photos[index];
    final isCover = index == 0;
    return SizedBox(
      width: _tile,
      height: _tile,
      child: Stack(
        children: [
          Positioned.fill(
            child: Material(
              color: EkbFormColors.fill,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: isCover ? null : () => onMakeCover(index),
                child: _image(photo),
              ),
            ),
          ),
          if (isCover)
            Positioned(
              left: 6,
              bottom: 6,
              right: 6,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xCC111111),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    coverLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ekbText(11, weight: FontWeight.w600, color: Colors.white),
                  ),
                ),
              ),
            ),
          if (photo.uploading)
            const Positioned(
              top: 4,
              left: 4,
              child: SizedBox(
                width: 22,
                height: 22,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xCC111111),
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(4),
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            top: 0,
            right: 0,
            child: Semantics(
              button: true,
              label: removeLabel,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onRemove(index),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: const BoxDecoration(
                      color: Color(0xCC111111),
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
            ),
          ),
        ],
      ),
    );
  }

  Widget _image(_ListingPhoto photo) {
    final bytes = photo.bytes;
    if (bytes != null && bytes.isNotEmpty) {
      return Image.memory(
        bytes,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: 320,
        errorBuilder: (_, __, ___) => const ColoredBox(color: EkbFormColors.fill),
      );
    }
    if (photo.url.isEmpty) {
      return const ColoredBox(color: EkbFormColors.fill);
    }
    return CachedNetworkImage(
      imageUrl: photo.url,
      cacheManager: EkbImageCacheManager.instance,
      fit: BoxFit.cover,
      memCacheWidth: 320,
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (_, __) => const ColoredBox(color: EkbFormColors.fill),
      errorWidget: (_, __, ___) => const ColoredBox(color: EkbFormColors.fill),
    );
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
