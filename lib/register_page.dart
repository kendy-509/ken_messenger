import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'app_settings.dart';
import 'package:flutter/services.dart';

import 'auth_service.dart';
import 'country_picker.dart';
import 'auth_gate.dart';
import 'nav.dart';

/// Enskripsyon: non, nimewo, modpas. Pa gen bio.
/// Foto anlè yo an stil panche menm jan ak premye paj la
/// (welcome): foto bul vyolèt yo nan mitan, pi gwo, dwat,
/// 2 foto yo bò kote l, pi piti, panche, dèyè l.
/// Menm chan, menm bouton ak login lan, animasyon dous.
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage>
    with SingleTickerProviderStateMixin {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _confirm = TextEditingController();
  final _recoveryAnswer = TextEditingController();
  String _recoveryQuestion = AuthService.recoveryQuestions.first;
  bool _obscureConfirm = true;
  final _password = TextEditingController();
  late final AnimationController _anim;
  late final Animation<double> _float;
  Country _country = kCountries.first;
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..forward();
    // Menm ti animasyon ak premye paj la: kat yo louvri dousman.
    _float = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _anim,
        curve: const Interval(0.15, 1, curve: Curves.easeOutBack),
      ),
    );
  }

  /// Ti animasyon dous: blòk la parèt epi monte an plas li.
  Widget _rise(Widget child, double start) {
    final animation = CurvedAnimation(
      parent: _anim,
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
    );
    return FadeTransition(
      opacity: animation,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, 18 * (1 - animation.value)),
          child: child,
        ),
        child: child,
      ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _confirm.dispose();
    _recoveryAnswer.dispose();
    _password.dispose();
    _anim.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (_loading) return;
    final name = _name.text.trim();
    if (name.length < 2) {
      setState(() => _error = AppSettings.instance.t('enterName'));
      return;
    }
    if (name.length > 60) {
      setState(() => _error = AppSettings.instance.t('nameTooLong'));
      return;
    }
    final phoneError = phoneValidationError(_country, _phone.text);
    if (phoneError != null) {
      setState(() => _error = phoneError);
      return;
    }
    if (_password.text.length < 6) {
      setState(() => _error = AppSettings.instance.t('passwordTooShort'));
      return;
    }
    if (_password.text.length > 72) {
      setState(() => _error = AppSettings.instance.t('passwordTooLong'));
      return;
    }
    if (_password.text != _password.text.trim()) {
      setState(
        () => _error =
            AppSettings.instance.t('passwordSpace'),
      );
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() => _error = AppSettings.instance.t('passwordMismatch'));
      return;
    }
    if (_recoveryAnswer.text.trim().length < 3) {
      setState(
        () => _error =
            AppSettings.instance.t('answerSecurityMin'),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AuthService.instance.signUp(
        name: _name.text,
        phone: fullPhoneNumber(_country, _phone.text),
        password: _password.text,
        recoveryQuestion: _recoveryQuestion,
        recoveryAnswer: _recoveryAnswer.text,
      );
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const AuthGate(freshLogin: true)),
        (_) => false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = AuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_loading,
      child: Scaffold(
      backgroundColor: const Color(0xFF0B0B0D),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background griy blan Kendy chwazi a, dèyè tout paj
          // enskripsyon an, san vwal dèyè a; anyen lòt nan paj la
          // pa chanje.
          Image.asset(
            'assets/images/register_background.jpg',
            fit: BoxFit.cover,
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  // Flèch retou a nan kwen anwo agòch, sou pwòp
                  // ranje l, byen chita — li pa sou kat yo, li pa
                  // bouche imaj yo.
                  _rise(
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 18),
                        child: Material(
                          color: Colors.black.withValues(alpha: 0.35),
                          shape: const CircleBorder(),
                          child: IconButton(
                            onPressed: _loading
                                ? null
                                : () => safePop(context),
                            icon: const Icon(
                              Icons.arrow_back,
                              size: 21,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                    0,
                  ),
                  const SizedBox(height: 8),
                  _rise(
                    AnimatedBuilder(
                      animation: _float,
                      builder: (context, _) =>
                          _TiltedCards(progress: _float.value),
                    ),
                    0,
                  ),
                  const SizedBox(height: 22),

                  _rise(
                    Column(
                      children: [
                        Text(
                          AppSettings.instance.t('createAccount'),
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: Colors.black,
                          ),
                        ),
                        SizedBox(height: 10),
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 36),
                          child: Text(
                            AppSettings.instance.t('termsLine'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              color: Color(0xFF8B7CF0),
                            ),
                          ),
                        ),
                      ],
                    ),
                    0.15,
                  ),
                  const SizedBox(height: 20),
                  _rise(
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      child: Column(
                        children: [
                          _field(
                            _name,
                            AppSettings.instance.t('fullName'),
                            textInputAction: TextInputAction.next,
                            enabled: !_loading,
                            autofillHints: const [AutofillHints.name],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              CountryCodeButton(
                                country: _country,
                                onChanged: (c) {
                                if (_loading) return;
                                setState(() => _country = c);
                              },
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _field(
                                  _phone,
                                  AppSettings.instance.t('phoneNumber'),
                                  keyboardType: TextInputType.phone,
                                  textInputAction: TextInputAction.next,
                                  enabled: !_loading,
                                  autofillHints: const [
                                    AutofillHints.telephoneNumber,
                                  ],
                                  formatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(12),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _field(
                            _password,
                            AppSettings.instance.t('password'),
                            obscure: _obscure,
                            enabled: !_loading,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [
                              AutofillHints.newPassword,
                            ],
                            suffix: IconButton(
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                              icon: Icon(
                                _obscure
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                size: 20,
                                color: const Color(0xFF9A9AA2),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _field(
                            _confirm,
                            AppSettings.instance.t('confirmPassword'),
                            obscure: _obscureConfirm,
                            enabled: !_loading,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [
                              AutofillHints.newPassword,
                            ],
                            suffix: IconButton(
                              onPressed: () => setState(
                                () => _obscureConfirm = !_obscureConfirm,
                              ),
                              icon: Icon(
                                _obscureConfirm
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                size: 20,
                                color: const Color(0xFF9A9AA2),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              AppSettings.instance.t('securityQuestion'),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF3A3A40),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1C1C20),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _recoveryQuestion,
                                isExpanded: true,
                                dropdownColor: const Color(0xFF1C1C20),
                                iconEnabledColor: const Color(0xFF9A9AA2),
                                style: const TextStyle(
                                  fontSize: 15,
                                  color: Colors.white,
                                ),
                                items: [
                                  for (final q
                                      in AuthService.recoveryQuestions)
                                    DropdownMenuItem<String>(
                                      value: q,
                                      child: Text(
                                        AppSettings.instance.t(q),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: _loading
                                    ? null
                                    : (q) {
                                        if (q == null) return;
                                        setState(
                                          () => _recoveryQuestion = q,
                                        );
                                      },
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _field(
                            _recoveryAnswer,
                            AppSettings.instance.t('yourAnswer'),
                            enabled: !_loading,
                            textInputAction: TextInputAction.done,
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              AppSettings.instance.t('rememberAnswer'),
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.4,
                                color: Color(0xFF3A3A40),
                              ),
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFFFF7A7A),
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: FilledButton(
                              onPressed: _loading ? null : _register,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF8B7CF0),
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: const Color(
                                  0xFF5B5296,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              child: _loading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.4,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(AppSettings.instance.t('signUp')),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                AppSettings.instance.t('alreadyAccount'),
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF3A3A40),
                                ),
                              ),
                              GestureDetector(
                                onTap: () {
                                  if (_loading) return;
                                  safePop(context);
                                },
                                child: Text(
                                  AppSettings.instance.t('signIn'),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF8B7CF0),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    0.3,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String hint, {
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    List<TextInputFormatter>? formatters,
    bool obscure = false,
    Widget? suffix,
    bool enabled = true,
    List<String>? autofillHints,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      inputFormatters: formatters,
      obscureText: obscure,
      enabled: enabled,
      autofillHints: autofillHints,
      style: const TextStyle(fontSize: 15, color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 15, color: Color(0xFF7C7C84)),
        filled: true,
        fillColor: const Color(0xFF1C1C20),
        suffixIcon: suffix,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 17,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF8B7CF0), width: 1.4),
        ),
      ),
    );
  }
}

/// Kat foto panche yo, menm jan ak premye paj la (welcome):
/// foto bul vyolèt yo nan mitan, pi gwo, dwat; 2 foto yo bò
/// kote l, pi piti, panche, dèyè l.
class _TiltedCards extends StatelessWidget {
  const _TiltedCards({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    // Kat mitan an yon ti jan pi laj, paske gen espas.
    final centerW = width * 0.54;
    final centerH = centerW * 1.18;
    final sideW = width * 0.34;
    final sideH = sideW * 1.32;
    final spread = (1 - progress.clamp(0.0, 1.0)) * 26;
    return SizedBox(
      height: centerH + 14,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: Offset(-(centerW * 0.58) + spread, 16),
            child: Transform.rotate(
              angle: -6 * math.pi / 180,
              child: _Card(
                asset: 'assets/images/register_left.jpg',
                width: sideW,
                height: sideH,
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(centerW * 0.58 - spread, 16),
            child: Transform.rotate(
              angle: 6 * math.pi / 180,
              child: _Card(
                asset: 'assets/images/register_right.jpg',
                width: sideW,
                height: sideH,
              ),
            ),
          ),
          Transform.scale(
            scale: 0.92 + 0.08 * progress.clamp(0.0, 1.0),
            child: _Card(
              asset: 'assets/images/register_center.jpg',
              width: centerW,
              height: centerH,
              elevated: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.asset,
    required this.width,
    required this.height,
    this.elevated = false,
  });

  final String asset;
  final double width;
  final double height;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: elevated ? 0.45 : 0.35),
            blurRadius: elevated ? 28 : 18,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Image.asset(asset, fit: BoxFit.cover),
      ),
    );
  }
}
