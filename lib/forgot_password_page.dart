import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_service.dart';
import 'country_picker.dart';
import 'nav.dart';

/// Modpas bliye (VAG A, pwopoze pou Kendy konfime): rekiperasyon
/// ak kesyon sekirite moun lan te chwazi nan enskripsyon an.
/// Repons lan verifye sou sèvè a (hashe, ak limit esè); okenn OTP.
/// Retounen yon mesaj siksè bay paj login lan lè l reyisi.
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _phone = TextEditingController();
  final _answer = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  Country _country = kCountries.first;
  bool _loading = false;
  bool _obscure = true;
  String? _question;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _answer.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _fetchQuestion() async {
    if (_loading) return;
    final phoneError = phoneValidationError(_country, _phone.text);
    if (phoneError != null) {
      setState(() => _error = phoneError);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final question = await AuthService.instance.recoveryQuestionForPhone(
        fullPhoneNumber(_country, _phone.text),
      );
      if (!mounted) return;
      if (question == null) {
        setState(() {
          _error = 'Aucune question de sécurité pour ce numéro. '
              'Contactez le support Ken Messenger.';
        });
        return;
      }
      setState(() => _question = question);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = AuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reset() async {
    if (_loading) return;
    if (_answer.text.trim().length < 3) {
      setState(() => _error = 'Entrez votre réponse à la question.');
      return;
    }
    if (_password.text.length < 6) {
      setState(
        () => _error = 'Mot de passe trop court (6 minimum).',
      );
      return;
    }
    if (_password.text != _password.text.trim()) {
      setState(
        () => _error =
            'Le mot de passe ne doit pas commencer ou finir par un espace.',
      );
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() => _error = 'Les mots de passe ne correspondent pas.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ok = await AuthService.instance.resetPasswordWithRecovery(
        phone: fullPhoneNumber(_country, _phone.text),
        answer: _answer.text,
        newPassword: _password.text,
      );
      if (!mounted) return;
      if (!ok) {
        setState(() {
          _error = 'Réponse incorrecte, ou trop de tentatives. '
              'Réessayez plus tard.';
        });
        return;
      }
      safePop(
        context,
        'Mot de passe réinitialisé. Connectez-vous avec le nouveau.',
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
            Image.asset(
              'assets/images/login_background.jpg',
              fit: BoxFit.cover,
            ),
            SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Material(
                        color: Colors.black.withValues(alpha: 0.35),
                        shape: const CircleBorder(),
                        child: IconButton(
                          onPressed: _loading ? null : () => safePop(context),
                          icon: const Icon(
                            Icons.arrow_back,
                            size: 21,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    const Text(
                      'Mot de passe oublié',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF8B7CF0),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14),
                      child: Text(
                        'Répondez à votre question de sécurité pour '
                        'choisir un nouveau mot de passe.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.45,
                          color: Color(0xFF8B7CF0),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        CountryCodeButton(
                          country: _country,
                          onChanged: (c) {
                            if (_loading || _question != null) return;
                            setState(() => _country = c);
                          },
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _field(
                            _phone,
                            'Numéro de téléphone',
                            keyboardType: TextInputType.phone,
                            enabled: !_loading && _question == null,
                            formatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(12),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (_question != null) ...[
                      const SizedBox(height: 18),
                      Text(
                        _question!,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF3A3A40),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _field(
                        _answer,
                        'Votre réponse',
                        enabled: !_loading,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 12),
                      _field(
                        _password,
                        'Nouveau mot de passe',
                        obscure: _obscure,
                        enabled: !_loading,
                        textInputAction: TextInputAction.next,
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
                      const SizedBox(height: 12),
                      _field(
                        _confirm,
                        'Confirmer le nouveau mot de passe',
                        obscure: _obscure,
                        enabled: !_loading,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _reset(),
                      ),
                    ],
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
                      height: 56,
                      child: FilledButton(
                        onPressed: _loading
                            ? null
                            : (_question == null ? _fetchQuestion : _reset),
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
                            : Text(
                                _question == null
                                    ? 'Continuer'
                                    : 'Réinitialiser le mot de passe',
                              ),
                      ),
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
    bool enabled = true,
    Widget? suffix,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      inputFormatters: formatters,
      obscureText: obscure,
      enabled: enabled,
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
