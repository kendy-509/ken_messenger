import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_service.dart';
import 'country_picker.dart';
import 'home_page.dart';

/// Enskripsyon: non, nimewo, modpas. Pa gen bio.
/// Menm jan ak paj login lan: karousèl foto anlè
/// (foto mont lan nan mitan enskripsyon an),
/// menm chan, menm bouton, animasyon dous.
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage>
    with SingleTickerProviderStateMixin {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _pageController = PageController(
    viewportFraction: 0.78,
    initialPage: 1,
  );
  late final AnimationController _anim;
  int _page = 1;

  // Foto mont lan nan mitan, 2 foto yo bò kote l,
  // menm jan ak carousel login lan.
  static const _photos = [
    'assets/images/register_left.jpg',
    'assets/images/register_center.jpg',
    'assets/images/register_right.jpg',
  ];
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
    _password.dispose();
    _pageController.dispose();
    _anim.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (_name.text.trim().length < 2) {
      setState(() => _error = 'Entrez votre nom.');
      return;
    }
    if (_phone.text.replaceAll(RegExp(r'[^0-9]'), '').length < 6) {
      setState(() => _error = 'Entrez votre numéro de téléphone.');
      return;
    }
    if (_password.text.length < 6) {
      setState(() => _error = 'Mot de passe trop court (6 minimum).');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AuthService.instance.signUp(
        name: _name.text,
        phone: fullPhoneNumber(_country, _phone.text),
        password: _password.text,
      );
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const HomePage()),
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
    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0D),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            children: [
              const SizedBox(height: 8),
              _rise(
                Stack(
                  children: [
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
                                  .position
                                  .hasContentDimensions) {
                                delta = (_pageController.page ?? 0) - i;
                              }
                              final scale = (1 - delta.abs() * 0.07).clamp(
                                0.9,
                                1.0,
                              );
                              return Transform.scale(
                                scale: scale,
                                child: child,
                              );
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
                                child: Image.asset(
                                  _photos[i],
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    Positioned(
                      top: 14,
                      left: 18,
                      child: Material(
                        color: Colors.black.withValues(alpha: 0.35),
                        shape: const CircleBorder(),
                        child: IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(
                            Icons.arrow_back,
                            size: 21,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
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
                const Column(
                  children: [
                    Text(
                      'Créer un compte',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: 10),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 36),
                      child: Text(
                        'En continuant, vous acceptez les conditions de Ken Messenger.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.45,
                          color: Color(0xFF9A9AA2),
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
                        'Nom complet',
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          CountryCodeButton(
                            country: _country,
                            onChanged: (c) => setState(() => _country = c),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _field(
                              _phone,
                              'Numéro de téléphone',
                              keyboardType: TextInputType.phone,
                              textInputAction: TextInputAction.next,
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
                        'Mot de passe',
                        obscure: _obscure,
                        suffix: IconButton(
                          onPressed: () => setState(() => _obscure = !_obscure),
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
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: FilledButton(
                          onPressed: _loading ? null : _register,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF8B7CF0),
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: const Color(0xFF5B5296),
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
                              : const Text("S'inscrire"),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'Déjà un compte ? ',
                            style: TextStyle(
                              fontSize: 14,
                              color: Color(0xFFC9C9D1),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.of(context).pop(),
                            child: const Text(
                              'Se connecter',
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
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      inputFormatters: formatters,
      obscureText: obscure,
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
