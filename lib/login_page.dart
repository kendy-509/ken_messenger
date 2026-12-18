import 'package:flutter/material.dart';
import 'app_settings.dart';
import 'package:flutter/services.dart';

import 'auth_service.dart';
import 'country_picker.dart';
import 'forgot_password_page.dart';
import 'auth_gate.dart';
import 'nav.dart';
import 'register_page.dart';

/// Entèfas 2: login modèl Kendy a 100% — fon nwa, karousèl foto
/// pase dwèt, chan nimewo + modpas, bouton vyolèt « Se connecter ».
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage>
    with SingleTickerProviderStateMixin {
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _pageController = PageController(
    viewportFraction: 0.78,
    initialPage: 1,
  );
  late final AnimationController _anim;
  int _page = 1;
  bool _loading = false;
  bool _obscure = true;
  Country _country = kCountries.first;
  String? _error;
  String? _info;

  // Foto orijinal login yo, jan yo te ye anvan.
  static const _photos = [
    'assets/images/login_1.jpg',
    'assets/images/login_2.jpg',
    'assets/images/login_3.jpg',
  ];

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..forward();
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
    _phone.dispose();
    _password.dispose();
    _pageController.dispose();
    _anim.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_loading) return;
    final phoneError = phoneValidationError(_country, _phone.text);
    if (phoneError != null) {
      setState(() => _error = phoneError);
      return;
    }
    final phone = fullPhoneNumber(_country, _phone.text);
    final password = _password.text;
    if (password.isEmpty) {
      setState(() => _error = AppSettings.instance.t('enterPassword'));
      return;
    }
    if (password.length < 6) {
      setState(() => _error = AppSettings.instance.t('passwordTooShort'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    try {
      await AuthService.instance.signIn(phone: phone, password: password);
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
    final height = MediaQuery.sizeOf(context).height;
    return PopScope(
      canPop: !_loading,
      child: Scaffold(
      backgroundColor: const Color(0xFF0B0B0D),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Background blan vag Kendy chwazi a, dèyè tout paj
          // Se connecter la, san vwal, pa flou; anyen lòt nan paj
          // la pa chanje.
          Image.asset(
            'assets/images/login_background.jpg',
            fit: BoxFit.cover,
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  _rise(
                    SizedBox(
                      height: height * 0.365,
                      child: PageView.builder(
                        controller: _pageController,
                        itemCount: _photos.length,
                        onPageChanged: (i) => setState(() => _page = i),
                        itemBuilder: (context, i) {
                          return AnimatedBuilder(
                            animation: _pageController,
                            builder: (context, child) {
                              var delta = 0.0;
                              if (_pageController
                                  .position.hasContentDimensions) {
                                delta = (_pageController.page ?? 0) - i;
                              }
                              final scale = (1 - delta.abs() * 0.07).clamp(
                                0.9,
                                1.0,
                              );
                              return Transform.scale(
                                  scale: scale, child: child);
                            },
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 7),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(26),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.45),
                                    blurRadius: 24,
                                    offset: const Offset(0, 14),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(26),
                                child:
                                    Image.asset(_photos[i], fit: BoxFit.cover),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    0,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_photos.length, (i) {
                      final active = i == _page;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                        width: active ? 22 : 8,
                        height: 8,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: active
                              ? const Color(0xFF8B7CF0)
                              : const Color(0xFF3A3A40),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 18),
                  _rise(
                    Column(
                      children: [
                        Text(
                          AppSettings.instance.t('welcomeBack'),
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF8B7CF0),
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
                                child: _Field(
                                  controller: _phone,
                                  hint: AppSettings.instance.t('phoneNumber'),
                                  keyboardType: TextInputType.phone,
                                  enabled: !_loading,
                                  autofillHints: const [
                                    AutofillHints.telephoneNumber,
                                  ],
                                  textInputAction: TextInputAction.next,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(12),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _Field(
                            controller: _password,
                            hint: AppSettings.instance.t('password'),
                            obscure: _obscure,
                            enabled: !_loading,
                            autofillHints: const [AutofillHints.password],
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _login(),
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
                          if (_info != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _info!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF0E9F6E),
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: FilledButton(
                              onPressed: _loading ? null : _login,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF8B7CF0),
                                foregroundColor: Colors.white,
                                disabledBackgroundColor:
                                    const Color(0xFF5B5296),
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
                                  : Text(AppSettings.instance.t('signIn')),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Center(
                            child: TextButton(
                              onPressed: _loading
                                  ? null
                                  : () async {
                                      final message =
                                          await safePush<String>(context,
                                        MaterialPageRoute<String>(
                                          builder: (_) =>
                                              const ForgotPasswordPage(),
                                        ),
                                      );
                                      if (!mounted || message == null) {
                                        return;
                                      }
                                      setState(() {
                                        _info = message;
                                        _error = null;
                                      });
                                    },
                              child: Text(
                                AppSettings.instance.t('forgotPassword'),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF7A68E8),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          // Ti bul blan: tèks pi gwo, tout bul la klike
                          // pou moun ka peze l san pwoblèm.
                          Center(
                            child: Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(999),
                              shadowColor: Colors.black.withValues(alpha: 0.35),
                              elevation: 6,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: () {
                                  if (_loading) return;
                                  safePush(context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => const RegisterPage(),
                                    ),
                                  );
                                },
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 15,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          AppSettings.instance.t('noAccountYet'),
                                          style: TextStyle(
                                            fontSize: 16.5,
                                            fontWeight: FontWeight.w500,
                                            color: Color(0xFF3A3A40),
                                          ),
                                        ),
                                        Text(
                                          AppSettings.instance.t('createAccount'),
                                          style: TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF7A68E8),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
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
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.obscure = false,
    this.suffix,
    this.enabled = true,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscure;
  final Widget? suffix;
  final bool enabled;
  final List<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      obscureText: obscure,
      enabled: enabled,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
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
