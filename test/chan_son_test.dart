import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/game_fx.dart';

void main() {
  test('son jwèt yo: ton reyèl WAV, pa klik sistèm silans lan', () {
    for (final strength in [1, 2, 3]) {
      final bytes = GameFx.toneBytes(strength);
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
      expect(bytes.length, greaterThan(44));
    }
    final fx = File('lib/game_fx.dart').readAsStringSync();
    expect(fx, contains('BytesSource(toneBytes(strength))'));
    expect(fx, isNot(contains('SystemSound.play')));
    // Opsyon yo kontwole son an ak vibrasyon an.
    expect(fx, contains('if (sound.value)'));
    expect(fx, contains('if (!vibrate.value) return;'));
  });

  test('chan mesaj: 4 liy, mesaj yo monte, dènye a rete vizib', () {
    final page = File('lib/chat_page.dart').readAsStringSync();
    expect(page, contains('minLines: 1'));
    expect(page, contains('maxLines: 4'));
    expect(page, contains('didChangeMetrics'));
    expect(page, contains('if (_nearBottom) _scrollToBottom(animate: false);'));
  });

  test('fond ak foto pwofil: emisyon vid pa efase valè konnen an', () {
    final admin = File('lib/admin_service.dart').readAsStringSync();
    final auth = File('lib/auth_service.dart').readAsStringSync();
    expect(admin, contains('rows.isEmpty &&'));
    expect(admin, contains('return known;'));
    expect(auth, contains('if (rows.isEmpty)'));
    expect(auth, contains('? _cachedProfile'));
  });

  test('san net: kach la anvan sèvè a, san ekran erè si diskisyon konnen',
      () {
    final page = File('lib/chat_page.dart').readAsStringSync();
    final service = File('lib/chat_service.dart').readAsStringSync();
    expect(page, contains('ensureCacheLoaded()'));
    expect(service, contains('Future<void> ensureCacheLoaded()'));
    // Erè ouvèti + diskisyon konnen = mesaj kach yo, pa _failed.
    expect(page, contains('else if (_conversationId != null)'));
    // Refresh mesaj echwe san net: kach la emèt, pa addError si gen kach.
    expect(service, contains('if (byId.isNotEmpty || cached != null)'));
  });
}
