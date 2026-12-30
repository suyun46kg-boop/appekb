import '/auth/auth_feedback.dart';
import '/auth/auth_ui.dart';
import '/auth/phone_input.dart';
import '/auth/supabase_auth/auth_util.dart';
import '/backend/supabase/supabase.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/flutter_flow/custom_functions.dart' as functions;
import '/index.dart';
import '/services/analytics_service.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'registrasia_model.dart';
export 'registrasia_model.dart';

class RegistrasiaWidget extends StatefulWidget {
  const RegistrasiaWidget({super.key});

  static String routeName = 'registrasia';
  static String routePath = '/registrasia';

  @override
  State<RegistrasiaWidget> createState() => _RegistrasiaWidgetState();
}

/// Two steps: 1) name + phone, 2) password. Both steps stay mounted (only
/// the active one is visible) so the OS sees phone + new password in one
/// autofill context and can offer to save the credentials.
class _RegistrasiaWidgetState extends State<RegistrasiaWidget> {
  late RegistrasiaModel _model;

  final _nameKey = GlobalKey<EkbTextFieldState>();
  final _phoneKey = GlobalKey<EkbTextFieldState>();
  final _passwordKey = GlobalKey<EkbTextFieldState>();

  late final TapGestureRecognizer _termsTap;
  late final TapGestureRecognizer _privacyTap;

  int _step = 0;
  bool _submitting = false;
  // Inline errors appear per step only after its button was pressed.
  bool _showStep1Errors = false;
  bool _showStep2Errors = false;

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => RegistrasiaModel());
    AnalyticsService.track('auth_start', {'method': 'register'});

    _model.namefildTextController ??= TextEditingController();
    _model.namefildFocusNode ??= FocusNode();

    _model.phoneTextController ??= TextEditingController();
    _model.phoneFocusNode ??= FocusNode();

    _model.passwordTextController ??= TextEditingController();
    _model.textFieldFocusNode1 ??= FocusNode();

    _termsTap = TapGestureRecognizer()..onTap = _openPolicy;
    _privacyTap = TapGestureRecognizer()..onTap = _openPolicy;
  }

  @override
  void dispose() {
    _termsTap.dispose();
    _privacyTap.dispose();
    _model.dispose();
    super.dispose();
  }

  String get _name => _model.namefildTextController?.text ?? '';
  String get _phone => phoneDigits(_model.phoneTextController?.text ?? '');
  String get _password => _model.passwordTextController?.text ?? '';

  bool get _nameValid => _name.trim().isNotEmpty;
  bool get _phoneValid => isValidPhone(_phone);
  bool get _passwordValid => functions.passlenth(_password) ?? false;
  bool get _step1Valid => _nameValid && _phoneValid;

  String _t(String key) => FFLocalizations.of(context).getText(key);

  void _openPolicy() => context.pushNamed(PolitpageWidget.routeName);

  void _refresh() => safeSetState(() {});

  void _trackError(String reason) => AnalyticsService.track('auth_error', {
        'method': 'register',
        'reason': reason,
      });

  bool _passwordStepTracked = false;

  // ---- steps -----------------------------------------------------------

  void _goToPasswordStep() {
    if (!_step1Valid) {
      _trackError(_nameValid ? 'form_phone' : 'form_name');
      safeSetState(() => _showStep1Errors = true);
      (_nameValid ? _phoneKey : _nameKey).currentState?.shake();
      return;
    }
    if (!_passwordStepTracked) {
      _passwordStepTracked = true;
      AnalyticsService.track('auth_password_step', {'method': 'register'});
    }
    safeSetState(() => _step = 1);
    // Let the slide-in start before the keyboard retargets.
    Future.delayed(const Duration(milliseconds: 200), () {
      if (mounted) _model.textFieldFocusNode1?.requestFocus();
    });
  }

  void _backToFirstStep() {
    FocusManager.instance.primaryFocus?.unfocus();
    safeSetState(() => _step = 0);
  }

  Future<void> _onSignUp() async {
    if (_submitting) return;
    if (!_step1Valid) {
      _backToFirstStep();
      return;
    }
    if (!_passwordValid) {
      _trackError('form_password');
      safeSetState(() => _showStep2Errors = true);
      _passwordKey.currentState?.shake();
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    safeSetState(() => _submitting = true);

    FFAppState().emailstate = '$_phone@app.com';
    FFAppState().hh1 = true;
    FFAppState().update(() {});
    GoRouter.of(context).prepareAuthEvent();

    final user = await authManager.createAccountWithEmail(
      context,
      valueOrDefault<String>(
        FFAppState().emailstate,
        'ssss@app.com',
      ),
      _model.passwordTextController.text,
    );

    if (!mounted) return;

    // Причину ошибки уже показал authManager.
    if (user == null) {
      safeSetState(() => _submitting = false);
      HapticFeedback.mediumImpact();
      return;
    }
    // При успехе кнопка остаётся заблокированной до перехода на следующий
    // экран — иначе повторное нажатие пыталось зарегистрировать тот же номер.

    HapticFeedback.lightImpact();
    // Lets the OS password manager offer to save the new credentials.
    TextInput.finishAutofillContext();

    try {
      await UserTable().insert({
        'nomer': FFAppState().emailstate,
        'id': currentUserUid,
        'name': _model.namefildTextController.text.trim(),
      });
    } catch (_) {
      _trackError('profile_save');
      if (!mounted) return;
      showAuthSnack(context, _t('authregp'));
      safeSetState(() => _submitting = false);
      return;
    }

    if (!mounted) return;
    GoRouter.of(context).clearRedirectLocation();
    context.goNamedAuth(
      CreateListingPageCopyWidget.routeName,
      mounted,
      ignoreRedirect: true,
    );
  }

  // ---- pieces ------------------------------------------------------------

  String _passwordHelper() {
    final missing = 8 - _password.length;
    if (_password.isEmpty || missing <= 0) {
      return _t('mjp8jm3a' /* Пароль должен содержать минимум 8 символов */);
    }
    return _t('authpwdleft').replaceAll('{n}', '$missing');
  }

  /// Keeps an inactive step mounted (for autofill) but hidden, untouchable
  /// and out of focus traversal / screen readers.
  Widget _stepView(int index, Widget child) {
    final active = _step == index;
    return IgnorePointer(
      ignoring: !active,
      child: ExcludeFocus(
        excluding: !active,
        child: ExcludeSemantics(
          excluding: !active,
          child: AnimatedOpacity(
            opacity: active ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: AnimatedSlide(
              offset: active
                  ? Offset.zero
                  : Offset(index < _step ? -0.06 : 0.06, 0),
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final title = _step == 0 ? _t('authintr1') : _t('authstep2t');
    final subtitle = _step == 0
        ? _t('authintr2')
        : _t('authstep2s').replaceAll(
            '{phone}',
            '+7 ${formatPhone(_phone)}',
          );
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topLeft,
        children: [...previous, if (current != null) current],
      ),
      child: AuthHeader(
        key: ValueKey(_step),
        title: title,
        subtitle: subtitle,
      ),
    );
  }

  Widget _stepOne() {
    return Column(
      children: [
        EkbTextField(
          key: _nameKey,
          controller: _model.namefildTextController!,
          focusNode: _model.namefildFocusNode!,
          label: _t('6x9p57c5' /* Имя */),
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _model.phoneFocusNode?.requestFocus(),
          onChanged: (_) => _refresh(),
          autofillHints: const [AutofillHints.name],
          errorText: _showStep1Errors && !_nameValid
              ? _t('authname1' /* Введите имя */)
              : null,
        ),
        const SizedBox(height: 14),
        EkbTextField(
          key: _phoneKey,
          controller: _model.phoneTextController!,
          focusNode: _model.phoneFocusNode!,
          label: _t('ehrfrdcl' /* Номер телефона */),
          prefixText: '+7 ',
          keyboardType: TextInputType.phone,
          inputFormatters: [PhoneInputFormatter()],
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _goToPasswordStep(),
          onChanged: (_) => _refresh(),
          autofillHints: const [
            AutofillHints.username,
            AutofillHints.telephoneNumberNational,
          ],
          helperText: _t('tcqkbk1z' /* Номер должен начинаться с 9 */),
          errorText: _showStep1Errors && !_phoneValid
              ? _t('authphn1' /* Номер телефона введён неверно */)
              : null,
        ),
      ],
    );
  }

  Widget _stepTwo() {
    return EkbTextField(
      key: _passwordKey,
      controller: _model.passwordTextController!,
      focusNode: _model.textFieldFocusNode1!,
      label: _t('iddpkkyn' /* Пароль */),
      obscurable: true,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _onSignUp(),
      onChanged: (_) => _refresh(),
      autofillHints: const [AutofillHints.newPassword],
      helperText: _passwordHelper(),
      errorText: _showStep2Errors && !_passwordValid
          ? _t('authpwd8' /* Пароль должен содержать минимум 8 символов */)
          : null,
    );
  }

  Widget _consentNotice() {
    final base = ekbText(12.5, color: EkbFormColors.text2, height: 1.45);
    final link = ekbText(
      12.5,
      weight: FontWeight.w600,
      color: EkbFormColors.accent,
      height: 1.45,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text.rich(
        TextSpan(
          style: base,
          children: [
            TextSpan(text: _t('rgstrm1ab')),
            TextSpan(text: _t('rgstrm2cd'), style: link, recognizer: _termsTap),
            TextSpan(text: _t('rgstrm3ef')),
            TextSpan(
              text: _t('rgstrm4gh'),
              style: link,
              recognizer: _privacyTap,
            ),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _footer() {
    final onFirst = _step == 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        EkbPrimaryButton(
          label: onFirst
              ? _t('authnext' /* Далее */)
              : _t('qy7d86gi' /* Создать аккаунт */),
          ready: onFirst ? _step1Valid : _passwordValid,
          loading: _submitting,
          onTap: onFirst ? _goToPasswordStep : _onSignUp,
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          child: onFirst
              ? Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: AuthSwitchLink(
                    question: _t('xormy5ux' /* Уже есть аккаунт? */),
                    action: _t('s9u462x1' /* Войти */),
                    onTap: () => authSwapTo(
                      context,
                      AvtoryzasiaWidget.routeName,
                    ),
                  ),
                )
              : _consentNotice(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<FFAppState>();

    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backToFirstStep();
      },
      child: AuthScaffold(
        onBack: () => _step == 0 ? context.safePop() : _backToFirstStep(),
        trailing: AuthStepProgress(step: _step, count: 2),
        footer: _footer(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _header(),
            const SizedBox(height: 32),
            AutofillGroup(
              child: Stack(
                children: [
                  _stepView(0, _stepOne()),
                  _stepView(1, _stepTwo()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
