import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/game_fx.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:ken_messenger/update_service.dart';

GameSession _session() => const GameSession(
      id: 's1',
      conversationId: 'c1',
      game: 'knife_hit',
      status: 'active',
      inviterId: 'me',
      inviteeId: 'other',
      xPlayerId: 'me',
      oPlayerId: 'other',
      turnId: 'me',
      board: '.........',
      winnerId: null,
      winningLine: null,
      rematchRequestedBy: null,
      round: 1,
      scoreX: 0,
      scoreO: 0,
      draws: 0,
    );

void main() {
  group('vag 3', () {
    test('lyen mise à jour: valab sèlman http/https ak host', () {
      expect(
          isValidUpdateUrl(
              'https://github.com/kendy-509/ken_messenger/releases/download/v1.0.1/KenMessenger.apk'),
          isTrue);
      expect(isValidUpdateUrl(''), isFalse);
      expect(isValidUpdateUrl('pa-yon-lyen'), isFalse);
      expect(isValidUpdateUrl('ftp://example.com/app.apk'), isFalse);
      expect(isValidUpdateUrl('https://'), isFalse);
    });

    test('foto advèsè an dirèk: sèlman advèsè a, fallback rete', () {
      final s = _session();
      expect(
        liveOtherPhotoUrl(
            {'id': 'other', 'photo_url': 'https://x/new.jpg'}, s, 'old',
            myId: 'me'),
        'https://x/new.jpg',
      );
      expect(
        liveOtherPhotoUrl(
            {'id': 'me', 'photo_url': 'https://x/mine.jpg'}, s, 'old',
            myId: 'me'),
        'old',
      );
      expect(liveOtherPhotoUrl(null, s, 'old', myId: 'me'), 'old');
      expect(
        liveOtherPhotoUrl({'id': 'other', 'photo_url': ''}, s, 'old',
            myId: 'me'),
        'old',
      );
    });

    test('sous: frame repaint, san fo ba, san tèks òfelen', () {
      final knife = File('lib/knife_page.dart').readAsStringSync();
      final balon = File('lib/balon_page.dart').readAsStringSync();
      final update = File('lib/update_service.dart').readAsStringSync();
      final settings = File('lib/app_settings.dart').readAsStringSync();
      final profile = File('lib/profile_page.dart').readAsStringSync();
      final fx = File('lib/game_fx.dart').readAsStringSync();
      final cache = File('lib/cached_image.dart').readAsStringSync();
      // Knife/Balon: frame notifier, pa setState chak frame.
      expect(knife, contains('_frame.value++'));
      expect(knife, isNot(contains('setState(() {});\n      final deadline')));
      expect(balon, contains('_frame.value++'));
      expect(balon, isNot(contains('if (mounted) setState(() {});')));
      expect(balon, contains('final now = st.serverNow();'));
      // Mise à jour: telechajman reyèl anndan APK a, pousantaj
      // oktè pa oktè (pa fo ba), enstalasyon Android apre.
      expect(update, isNot(contains('2400')));
      expect(update, contains('Stream<UpdateDownloadEvent> download'));
      expect(update, contains('ken_messenger/install'));
      expect(update, contains("t('updateError')"));
      // About vèsyon otomatik, òfelen retire, updateError 4 lang.
      expect(profile, contains(r'$kCurrentVersion'));
      expect(settings, isNot(contains('gameDevin')));
      expect(settings, isNot(contains('gameVerite')));
      expect("'updateError'".allMatches(settings).length, 4);
      // Verrou son + pwoteksyon avatar aktif.
      expect(fx, contains('_soundQueue'));
      expect(cache, contains('protected.contains(file.path)'));
      // Tout 6 paj jwèt branche foto an dirèk.
      for (final page in [
        'ludo_page',
        'vrai_page',
        'kesyon_page',
        'kat_page',
        'balon_page',
        'knife_page',
      ]) {
        expect(File('lib/$page.dart').readAsStringSync(),
            contains('LiveGamePhotoBuilder'),
            reason: page);
      }
    });
  });
}
