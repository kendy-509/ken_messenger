import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/vag4_service.dart';
import 'package:ken_messenger/voice_room_service.dart';

void main() {
  test('antèt Akèy: rechèch/Support sèk blan plat 42, san imaj 3D', () {
    final shell = File('lib/shell_page.dart').readAsStringSync();
    final admin = File('lib/admin_widgets.dart').readAsStringSync();
    expect(shell, contains('Icons.search_rounded'));
    expect(shell, isNot(contains('searchIconBytes')));
    expect(admin, contains('Icons.support_agent_rounded'));
    expect(admin, isNot(contains("t('support')")));
  });
  group('Vag4 B2 efemè', () {
    test('expiresAt 24h/7j, desaktive null', () {
      final now = DateTime(2026, 12, 23, 10);
      expect(
          EphemeralLogic.expiresAtFor(
              createdAt: now, durationSec: EphemeralLogic.daySec),
          now.add(const Duration(days: 1)));
      expect(
          EphemeralLogic.expiresAtFor(
              createdAt: now, durationSec: EphemeralLogic.weekSec),
          now.add(const Duration(days: 7)));
      expect(EphemeralLogic.expiresAtFor(createdAt: now, durationSec: null),
          isNull);
      expect(EphemeralLogic.normalizeDurationSec(123), isNull);
    });
  });
  group('Vag4 B1 vitès', () {
    test('sik 1-1.5-2-1', () {
      expect(VoiceSpeedLogic.next(1), 1.5);
      expect(VoiceSpeedLogic.next(1.5), 2);
      expect(VoiceSpeedLogic.next(2), 1);
    });
  });
  group('Vag4 B4 son', () {
    test('chanèl apa pa son', () {
      final ids = ContactSoundLogic.options.map((o) => o.channelId).toSet();
      expect(ids.length, ContactSoundLogic.options.length);
    });
  });
  group('Vag4 #18 rezo fèb', () {
    test('priyorite tèks/vokal, videyo pa otomatik', () {
      expect(WeakNetworkLogic.priorityRank('text'),
          lessThan(WeakNetworkLogic.priorityRank('video')));
      expect(
          WeakNetworkLogic.shouldAutoDownload(
              kind: "video", weakNetwork: true, sizeBytes: 1000000),
          isFalse);
      expect(
          WeakNetworkLogic.shouldAutoDownload(
              kind: "voice", weakNetwork: true, sizeBytes: 100000),
          isTrue);
    });
  });
  group('Vag4 #14 salon', () {
    test('2-5 zanmi', () {
      expect(VoiceRoomLogic.validFriendCount(2), isTrue);
      expect(VoiceRoomLogic.validFriendCount(5), isTrue);
      expect(VoiceRoomLogic.validFriendCount(6), isFalse);
    });
  });
}
