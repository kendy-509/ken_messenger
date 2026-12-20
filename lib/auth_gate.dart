import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'chat_service.dart';
import 'home_page.dart';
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

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  _GateState _state = _GateState.checking;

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
    SecurityService.instance.stopWatching();
    await ChatService.instance.clearAccountCache();
    await AuthService.instance.signOutLocal();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppSettings.instance.t('sessionEndedOtherDevice')),
        behavior: SnackBarBehavior.floating,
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
      if (status['device_revoked'] == true) {
        await _revoked();
        return;
      }
      if (status['device_trusted'] == true) {
        _enter();
        return;
      }
      if (status['pin_enabled'] == true) {
        if (_state != _GateState.trusted) {
          setState(() => _state = _GateState.needsPin);
        } else {
          // Te antre depi kach la men sèvè a di aparèy la pa
          // konfyans ankò: fèmen sesyon an.
          await _revoked();
        }
        return;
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
                    onPressed: () => AuthService.instance.signOutLocal(),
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
