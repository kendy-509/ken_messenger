import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'qr_profile_page.dart';
import 'security_service.dart';

/// Deep-link QR a (Vag 1, Pwen 13a): lè yon moun eskane QR la
/// ak kamera natif telefòn lan oswa peze lyen pataje a deyò
/// app la, Android louvri Ken Messenger sou
/// `kenmessenger://user/<uuid>` epi MainActivity voye lyen an
/// isit la pa kanal `ken_messenger/deep_link` la.
///
/// Règ yo:
/// - parse strik la (`parseKenMessengerProfileLink`) deside:
///   lyen envalab = silans, janm crash, janm nimewo;
/// - dekonekte: lyen an rete an atant an memwa sèlman, li
///   louvri yon sèl fwa apre login + pòt sekirite (PIN) la pase;
/// - menm lyen an pandan fèy la deja louvri = pa 2 fèy anpile.
class DeepLinkService {
  DeepLinkService._();
  static final DeepLinkService instance = DeepLinkService._();

  static const MethodChannel _channel =
      MethodChannel('ken_messenger/deep_link');

  GlobalKey<NavigatorState>? _navigatorKey;
  bool _initialized = false;
  String? _pendingUserId;
  bool _opening = false;
  Timer? _retryTimer;

  /// User_id k ap tann login/pòt la (tès + dyagnostik).
  String? get pendingUserId => _pendingUserId;

  /// Branche kanal natif la epi li lyen inisyal la (app la te
  /// fèmen lè lyen an te peze). Idanpotan: 2yèm apèl la pa fè anyen.
  Future<void> init({required GlobalKey<NavigatorState> navigatorKey}) async {
    _navigatorKey = navigatorKey;
    if (_initialized) {
      unawaited(_tryOpen());
      return;
    }
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onLink') {
        handleLink(call.arguments?.toString());
      }
      return null;
    });
    try {
      final initial = await _channel.invokeMethod<String>('initialLink');
      handleLink(initial);
    } catch (_) {
      // Platfòm san kanal la (tès, lòt OS): silans, app la mache.
    }
  }

  /// Resevwa yon lyen brit (kanal natif la oswa tès). Envalab =
  /// inyore an silans. Valab = an atant, epi eseye louvri l.
  void handleLink(String? raw) {
    final userId = parseKenMessengerProfileLink(raw);
    if (userId == null) return;
    if (_opening && _pendingUserId == userId) return;
    _pendingUserId = userId;
    unawaited(_tryOpen());
  }

  /// Login fèk pase: eseye louvri lyen an atant la.
  void notifySignedIn() => unawaited(_tryOpen());

  /// Dekoneksyon: lyen an atant la efase, li pa pase bay
  /// pwochen kont ki konekte a.
  void clearPending() {
    _pendingUserId = null;
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  bool get _gatePassed {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return false;
    final sec = SecurityService.instance;
    // Pòt PIN lan poko pase (aparèy enkoni + PIN aktive, oswa
    // verifikasyon an poko fini): lyen an tann, li pa janm
    // kontoune pòt sekirite a. Lè PIN lan pase oswa aparèy la
    // anrejistre, gateTrusted vin true.
    return sec.gateUid == uid && sec.gateTrusted;
  }

  Future<void> _tryOpen() async {
    final userId = _pendingUserId;
    if (userId == null || _opening) return;
    final context = _navigatorKey?.currentContext;
    if (context == null || !_gatePassed) {
      // Navigator a poko pare, dekonekte, oswa pòt PIN lan
      // poko pase: re-eseye dousman jous kondisyon yo reyini.
      _retryTimer?.cancel();
      _retryTimer = Timer(const Duration(milliseconds: 700), () {
        unawaited(_tryOpen());
      });
      return;
    }
    _retryTimer?.cancel();
    _retryTimer = null;
    _pendingUserId = null;
    _opening = true;
    try {
      final result = await openKenProfileLink(
        context,
        userId,
        dark: AppSettings.instance.dark.value,
      );
      if (!context.mounted) return;
      final t = AppSettings.instance.t;
      if (result == OpenKenProfileResult.notFound ||
          result == OpenKenProfileResult.error) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                result == OpenKenProfileResult.notFound
                    ? t('qrUserNotFound')
                    : t('error'),
              ),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              margin: const EdgeInsets.fromLTRB(22, 0, 22, 22),
            ),
          );
      }
    } finally {
      _opening = false;
      // Yon lòt lyen te rive pandan fèy la te louvri: trete l.
      if (_pendingUserId != null) unawaited(_tryOpen());
    }
  }
}
