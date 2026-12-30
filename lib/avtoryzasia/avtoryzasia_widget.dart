import '/auth/auth_ui.dart';
import '/auth/phone_input.dart';
import '/auth/supabase_auth/auth_util.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/index.dart';
import '/services/analytics_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'avtoryzasia_model.dart';
export 'avtoryzasia_model.dart';

class AvtoryzasiaWidget extends StatefulWidget {
  const AvtoryzasiaWidget({super.key});

  static String routeName = 'avtoryzasia';
  static String routePath = '/avtoryzasia';

  @override
  State<AvtoryzasiaWidget> createState() => _AvtoryzasiaWidgetState();
}

class _AvtoryzasiaWidgetState extends State<AvtoryzasiaWidget> {
  late AvtoryzasiaModel _model;

  final _phoneKey = GlobalKey<EkbTextFieldState>();
  final _passwordKey = GlobalKey<EkbTextFieldState>();

  bool _submitting = false;
  // Inline errors appear only after the first submit attempt.
  bool _showErrors = false;

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => AvtoryzasiaModel());
    AnalyticsService.track('auth_start', {'method': 'login'});

    _model.emailTextController ??= TextEditingController();
    _model.textFieldFocusNode1 ??= FocusNode();

    _model.passwordTextController ??= TextEditingController();
    _model.textFieldFocusNode2 ??= FocusNode();
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  String get _phone => phoneDigits(_model.emailTextController?.text ?? '');
  String get _password => _model.passwordTextController?.text ?? '';

  bool get _phoneValid => isValidPhone(_phone, requireMobile: false);
  bool get _passwordValid => _password.isNotEmpty;
  bool get _formValid => _phoneValid && _passwordValid;

  String _t(String key) => FFLocalizations.of(context).getText(key);

  Future<void> _onLogin() async {
    if (_submitting) return;
    if (!_formValid) {
      AnalyticsService.track('auth_error', {
        'method': 'login',
        'reason': _phoneValid ? 'form_password' : 'form_phone',
      });
      safeSetState(() => _showErrors = true);
      (_phoneValid ? _passwordKey : _phoneKey).currentState?.shake();
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    safeSetState(() => _submitting = true);
    GoRouter.of(context).prepareAuthEvent();

    final user = await authManager.signInWithEmail(
      context,
      '$_phone@app.com',
      _model.passwordTextController.text,
    );

    if (!mounted) return;
    safeSetState(() => _submitting = false);

    // The auth manager has already shown the reason.
    if (user == null) {
      HapticFeedback.mediumImpact();
      return;
    }

    HapticFeedback.lightImpact();
    // Lets the OS password manager offer to save the credentials.
    TextInput.finishAutofillContext();
    context.goNamedAuth(ProfileWidget.routeName, mounted);
  }

  @override
  Widget build(BuildContext context) {
    context.watch<FFAppState>();

    return AuthScaffold(
      onBack: () => context.safePop(),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          EkbPrimaryButton(
            label: _t('0cagfuef' /* Войти */),
            ready: _formValid,
            loading: _submitting,
            onTap: _onLogin,
          ),
          const SizedBox(height: 4),
          AuthSwitchLink(
            question: _t('kbl08rsq' /* Нет аккаунта? */),
            action: _t('uglilzyw' /* Создать аккаунт */),
            onTap: () => authSwapTo(context, RegistrasiaWidget.routeName),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthHeader(
            title: _t('b23siiyt' /* Вход */),
            subtitle: _t('authintl2'),
          ),
          const SizedBox(height: 32),
          AutofillGroup(
            child: Column(
              children: [
                EkbTextField(
                  key: _phoneKey,
                  controller: _model.emailTextController!,
                  focusNode: _model.textFieldFocusNode1!,
                  label: _t('tsagqfgt' /* Номер телефона */),
                  prefixText: '+7 ',
                  keyboardType: TextInputType.phone,
                  inputFormatters: [PhoneInputFormatter()],
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) =>
                      _model.textFieldFocusNode2?.requestFocus(),
                  onChanged: (_) => safeSetState(() {}),
                  autofillHints: const [
                    AutofillHints.username,
                    AutofillHints.telephoneNumberNational,
                  ],
                  errorText: _showErrors && !_phoneValid
                      ? _t('authphn1' /* Номер телефона введён неверно */)
                      : null,
                ),
                const SizedBox(height: 14),
                EkbTextField(
                  key: _passwordKey,
                  controller: _model.passwordTextController!,
                  focusNode: _model.textFieldFocusNode2!,
                  label: _t('mojwaje4' /* Пароль */),
                  obscurable: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _onLogin(),
                  onChanged: (_) => safeSetState(() {}),
                  autofillHints: const [AutofillHints.password],
                  errorText: _showErrors && !_passwordValid
                      ? _t('authpwd1' /* Введите пароль */)
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
