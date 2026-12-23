import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_service.dart';
import 'ken_log.dart';
import 'push_service.dart';

/// Pwen 2 — deteksyon kaptire ekran nan diskisyon 1-1 yo.
///
/// Android 14 (API 34) `DETECT_SCREEN_CAPTURE`: sistèm lan avèti
/// app la lè moun lan fè yon screenshot pandan diskisyon an devan.
/// Nou voye yon mesaj sistèm kind='screenshot' bay lòt moun lan
/// (pil santre nan chat la + aperçu + push), ak debounce 5 segond
/// pou yon rafale kaptire pa inonde diskisyon an.
///
/// Sa li PA fè:
/// - li pa bloke kaptire a (FLAG_SECURE rete sèlman kote li te ye
///   deja: vue unique + kòf la);
/// - mesaj sistèm lan pa konte kòm non-li (unread) ni kòm
///   aktivite streak (kliyan + SQL `sql-capture-ecran-v1.txt`);
/// - anba API 34, okenn deteksyon (limit Android, di onètman).
class ScreenshotDebouncer {
  ScreenshotDebouncer({this.window = const Duration(seconds: 5)});

  final Duration window;
  DateTime? _lastAccepted;

  /// True si kaptire a dwe voye alèt la; fo si li tonbe nan
  /// fenèt debounce la apre dènye alèt aksepte a.
  bool accept(DateTime now) {
    final last = _lastAccepted;
    if (last != null && now.difference(last) < window) return false;
    _lastAccepted = now;
    return true;
  }

  void reset() => _lastAccepted = null;
}

/// Kondisyon pi pou voye alèt la: diskisyon 1-1 nòmal sèlman
/// (pa chan support/admin lan), debloke, vizib devan, app la
/// resumed. Yon kaptire sou ekran kadna a oswa sou yon lòt paj
/// pa janm voye alèt.
bool shouldSendScreenshotAlert({
  required bool support,
  required bool unlocked,
  required bool loading,
  required bool failed,
  required bool routeCurrent,
  required bool resumed,
  required String? conversationId,
  required bool blockedByMe,
}) {
  return !support &&
      unlocked &&
      !loading &&
      !failed &&
      routeCurrent &&
      resumed &&
      !blockedByMe &&
      conversationId != null &&
      conversationId.isNotEmpty;
}

class ScreenCaptureService {
  ScreenCaptureService._();
  static final ScreenCaptureService instance = ScreenCaptureService._();

  static const EventChannel _channel =
      EventChannel('ken_messenger/screen_capture');

  Stream<void>? _events;

  /// Evènman kaptire yo (yon sèl abònman platfòm, pataje).
  /// Sou platfòm/API san sipò, stream lan rete an silans.
  Stream<void> get events =>
      _events ??= _channel.receiveBroadcastStream().map((_) {});

  String _newUuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int start, int end) => bytes
        .sublist(start, end)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
  }

  /// Voye mesaj sistèm kaptire a sou sèvè a epi mande push la.
  /// Retounen false an silans si sèvè a refize (egz. SQL kind la
  /// poko kouri): kaptire a pa janm krache chat la.
  Future<bool> sendScreenshotAlert(String conversationId) async {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null || conversationId.isEmpty) return false;
    final id = _newUuid();
    try {
      await Supabase.instance.client.from('messages').insert({
        'id': id,
        'conversation_id': conversationId,
        'sender_id': uid,
        'kind': screenshotMessageKind,
        'body': '',
      }).timeout(const Duration(seconds: 15));
    } catch (error) {
      logError('screenshotAlert', error);
      return false;
    }
    PushService.notifyMessage(id);
    return true;
  }
}
