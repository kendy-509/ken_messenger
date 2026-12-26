import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'chat_service.dart';
import 'home_page.dart';
import 'login_page.dart';
import 'security_page.dart';
import 'security_service.dart';
import 'welcome_page.dart';

/// Pòt sekirite a anvan Akèy la:
/// - aparèy konfyans: antre dirèk, san PIN, san chajman;
/// - nouvo aparèy + PIN aktive: ekran PIN lan anvan tout bagay;
/// - nouvo aparèy san PIN: anrejistre kòm sèl sesyon an (lòt
///   telefòn lan dekonekte otomatikman sou sèvè a);
/// - aparèy revoke: dekoneksyon lokal touswit.
/// Demaraj frèt san rezo: sesyon sove a rete (kach la mache),
/// verifikasyon an refèt lè app la retounen devan.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, this.freshLogin = false});
  final bool freshLogin;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

enum _GateState { checking, trusted, needsPin, error }

enum GateDecision { enter, needsPin, register, revoked }

/// Desizyon pòt la, lojik pi pou tès yo:
/// - aparèy revoke + sesyon restore (san modpas frèch): dekonekte;
/// - aparèy revoke + login frèch (modpas fèk pwouve): PA dekonekte,
///   PIN aktive = ekran PIN, san PIN = anrejistre epi antre
///   (lòt aparèy la dekonekte sou sèvè a). Se koreksyon bouk la.
GateDecision decideGate({
  required bool freshLogin,
  required bool revoked,
  required bool trusted,
  required bool pinEnabled,
}) {
  if (trusted && !revoked) return GateDecision.enter;
  if (revoked && !freshLogin) return GateDecision.revoked;
  if (pinEnabled) return GateDecision.needsPin;
  return GateDecision.register;
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  _GateState _state = _GateState.checking;
  bool _entered = false;
  bool _revokeHandled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SecurityService.instance.onSessionRevoked = _revoked;
    // Demaraj enstantane: aparèy konfyans koni = antre touswit,
    // verifikasyon sèvè a an background. PIN aktive + aparèy
    // enkoni = ekran PIN lan touswit, san ekran nwa k ap reflechi.
    final sec = SecurityService.instance;
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null && sec.gateUid == uid && !widget.freshLogin) {
      if (sec.gateTrusted) {
        _state = _GateState.trusted;
        sec.watchRevocation();
        _check(background: true);
        return;
      }
      if (sec.gatePinEnabled) {
        _state = _GateState.needsPin;
        _check(background: true);
        return;
      }
    }
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (SecurityService.instance.onSessionRevoked == _revoked) {
      SecurityService.instance.onSessionRevoked = null;
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _state == _GateState.trusted) {
      _recheckRevoked();
    }
  }

  Future<void> _revoked() async {
    // Gad anti-repetisyon: realtime + background + retou devan
    // ka rele l an menm tan, mesaj la parèt yon sèl fwa.
    if (_revokeHandled) return;
    // Login frèch poko antre: aparèy la make revoke paske lòt
    // telefòn lan te konekte, men modpas la fèk pwouve — pa
    // dekonekte, _check() ap mande PIN oswa anrejistre aparèy la.
    if (widget.freshLogin && !_entered) return;
    _revokeHandled = true;
    SecurityService.instance.stopWatching();
    await ChatService.instance.clearAccountCache();
    await AuthService.instance.signOutLocal();
    if (!mounted) return;
    final t = AppSettings.instance.t;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t('sessionEndedOtherDevice')),
        behavior: SnackBarBehavior.floating,
        // Mesaj la anlè bouton Commencer a, li pa janm kouvri l.
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 110),
        duration: const Duration(seconds: 10),
        showCloseIcon: true,
        action: SnackBarAction(
          label: t('reconnect'),
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const LoginPage()),
            );
          },
        ),
      ),
    );
  }

  Future<void> _recheckRevoked() async {
    try {
      final status = await SecurityService.instance.status();
      if (status['device_revoked'] == true) await _revoked();
    } catch (_) {
      // San rezo: nou kenbe sesyon an, pwochen retou a re-verifye.
    }
  }

  Future<void> _check({bool background = false}) async {
    if (Supabase.instance.client.auth.currentSession == null) {
      if (mounted) setState(() => _state = _GateState.error);
      return;
    }
    try {
      final status = await SecurityService.instance.status();
      if (!mounted) return;
      final decision = decideGate(
        freshLogin: widget.freshLogin,
        revoked: status['device_revoked'] == true,
        trusted: status['device_trusted'] == true,
        pinEnabled: status['pin_enabled'] == true,
      );
      switch (decision) {
        case GateDecision.revoked:
          await _revoked();
          return;
        case GateDecision.enter:
          _enter();
          return;
        case GateDecision.needsPin:
          if (_state != _GateState.trusted) {
            setState(() => _state = _GateState.needsPin);
          } else {
            // Te antre depi kach la men sèvè a di aparèy la pa
            // konfyans ankò: fèmen sesyon an.
            await _revoked();
          }
          return;
        case GateDecision.register:
          break;
      }
      final registered = await SecurityService.instance.registerDevice();
      if (!mounted) return;
      if (registered == 'needs_pin') {
        setState(() => _state = _GateState.needsPin);
      } else {
        _enter();
      }
    } catch (_) {
      if (!mounted || background) return;
      // SQL poko deplwaye oswa san rezo nan demaraj frèt: pa bloke
      // moun lan deyò app li a. Login frèch: fail-closed ak re-esè.
      setState(
        () => _state =
            widget.freshLogin ? _GateState.error : _GateState.trusted,
      );
      if (!widget.freshLogin) SecurityService.instance.watchRevocation();
    }
  }

  void _enter() {
    _entered = true;
    SecurityService.instance.watchRevocation();
    SecurityService.instance.touch();
    if (mounted) setState(() => _state = _GateState.trusted);
  }

  @override
  Widget build(BuildContext context) {
    if (Supabase.instance.client.auth.currentSession == null) {
      return const WelcomePage();
    }
    switch (_state) {
      case _GateState.trusted:
        return const HomePage();
      case _GateState.needsPin:
        return PinVerifyPage(onVerified: _enter);
      case _GateState.checking:
        // Ekran net san spinner: verifikasyon an rapid (yon RPC),
        // fond app la sèlman, pa gen sèk k ap vire.
        final dark = AppSettings.instance.dark.value;
        return Scaffold(
          backgroundColor: dark ? const Color(0xFF0B0B0D) : Colors.white,
          body: Center(
            child: Image.asset(
              'assets/images/logo.jpg',
              width: 96,
              height: 96,
              errorBuilder: (context, error, stack) => const Icon(
                Icons.chat_bubble_rounded,
                size: 72,
                color: Color(0xFF2F7CF6),
              ),
            ),
          ),
        );
      case _GateState.error:
        final t = AppSettings.instance.t;
        final dark = AppSettings.instance.dark.value;
        final fg = dark ? Colors.white : const Color(0xFF111114);
        return Scaffold(
          backgroundColor: dark ? const Color(0xFF0B0B0D) : Colors.white,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    size: 56,
                    color: Color(0xFF2F7CF6),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    t('securityCheckFailed'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, height: 1.4, color: fg),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () {
                      setState(() => _state = _GateState.checking);
                      _check();
                    },
                    child: Text(t('retry')),
                  ),
                  TextButton(
                    onPressed: () async {
                      // Dekoneksyon eksplisit: kach kont lan efase
                      // anvan sesyon an fèmen, menm jan ak lòt
                      // chemen logout yo (pwofil, kont bloke,
                      // sesyon revoke). Pwochen kont lan pa wè
                      // mesaj ansyen an.
                      await ChatService.instance.clearAccountCache();
                      await AuthService.instance.signOutLocal();
                    },
                    child: Text(t('logout')),
                  ),
                ],
              ),
            ),
          ),
        );
    }
  }
}
