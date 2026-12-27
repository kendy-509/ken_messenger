import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/salon_service.dart';
import 'package:ken_messenger/voice_room_service.dart';

/// Pati B Salons: limit 10 vokal / 20 tèks, prezans heartbeat
/// (fantòm « 1 dedans » an), koulè non stab, mesaj sistèm.
void main() {
  group('Salon vokal 10 max', () {
    test('1 a 9 zanmi + kreyatè = 10 max', () {
      expect(VoiceRoomLogic.minFriends, 1);
      expect(VoiceRoomLogic.maxFriends, 9);
      expect(VoiceRoomLogic.maxMembers, 10);
      expect(VoiceRoomLogic.validFriendCount(0), isFalse);
      expect(VoiceRoomLogic.validFriendCount(1), isTrue);
      expect(VoiceRoomLogic.validFriendCount(9), isTrue);
      expect(VoiceRoomLogic.validFriendCount(10), isFalse);
    });

    test('prezans: heartbeat fre sèlman, fantòm pa konte', () {
      final now = DateTime(2026, 12, 27, 12);
      // Ansyen liy: left_at null, san heartbeat = fantòm.
      expect(
        VoiceRoomLogic.isPresent(leftAt: null, lastSeenAt: null, now: now),
        isFalse,
      );
      // Heartbeat 10 s: aktif.
      expect(
        VoiceRoomLogic.isPresent(
          leftAt: null,
          lastSeenAt: now.subtract(const Duration(seconds: 10)),
          now: now,
        ),
        isTrue,
      );
      // Heartbeat 46 s: ekspire.
      expect(
        VoiceRoomLogic.isPresent(
          leftAt: null,
          lastSeenAt: now.subtract(const Duration(seconds: 46)),
          now: now,
        ),
        isFalse,
      );
      // Kite: left_at make = deyò menm si heartbeat fre.
      expect(
        VoiceRoomLogic.isPresent(
          leftAt: now,
          lastSeenAt: now,
          now: now,
        ),
        isFalse,
      );
    });

    test('activeCount konte sèlman moun aktif yo', () {
      final now = DateTime(2026, 12, 27, 12);
      VoiceRoomMember member(String id, DateTime? seen, [DateTime? left]) =>
          VoiceRoomMember(
            userId: id,
            role: 'member',
            displayName: '',
            phone: '5090000000$id',
            lastSeenAt: seen,
            leftAt: left,
          );
      final members = [
        member('1', now.subtract(const Duration(seconds: 5))),
        member('2', null), // fantòm
        member('3', now.subtract(const Duration(minutes: 5))),
        member('4', now, now), // kite
      ];
      expect(VoiceRoomLogic.activeCount(members, now), 1);
    });
  });

  group('Salon tèks 20 max', () {
    test('1 a 19 zanmi + kreyatè = 20 max', () {
      expect(SalonLogic.maxTextMembers, 20);
      expect(SalonLogic.validTextFriendCount(0), isFalse);
      expect(SalonLogic.validTextFriendCount(1), isTrue);
      expect(SalonLogic.validTextFriendCount(19), isTrue);
      expect(SalonLogic.validTextFriendCount(20), isFalse);
    });

    test('koulè non an stab pou menm moun lan', () {
      const id = 'user-abc-123';
      expect(SalonLogic.colorIndexFor(id, 10),
          SalonLogic.colorIndexFor(id, 10));
      expect(SalonLogic.colorIndexFor(id, 10), inInclusiveRange(0, 9));
    });

    test('mesaj sistèm parse', () {
      final parsed =
          SalonLogic.parseSystem('{"event":"joined","target_id":"u2"}');
      expect(parsed?.event, 'joined');
      expect(parsed?.targetId, 'u2');
      expect(SalonLogic.parseSystem('pa json'), isNull);
    });

    test('badj yo ekspoze jan kontra a mande l', () {
      expect(SalonService.instance.textUnreadRooms.value, isA<int>());
      expect(SalonService.instance.vocalActive.value, isA<bool>());
    });
  });

  group('Sous salon yo', () {
    test('avatar lèt retire nan paj vokal la (KenAvatar toupatou)', () {
      final page = File('lib/voice_room_page.dart').readAsStringSync();
      expect(page, contains('KenAvatar'));
      expect(page, isNot(contains('_initialBox')));
      expect(page, isNot(contains('label[0]')));
    });

    test('kat vokal la: badj Actif sèlman si aktif >= 1', () {
      final page = File('lib/voice_room_page.dart').readAsStringSync();
      expect(page, contains('final live = active >= 1'));
      expect(page, contains("salonActiveMembers"));
    });

    test('konpozè tèks la: + / Ekri / mikwo, san kamera ekstra', () {
      final page = File('lib/salon_text_page.dart').readAsStringSync();
      expect(page, contains('Icons.add_rounded'));
      expect(page, contains('Icons.mic_none_rounded'));
      expect(page, contains('EmojiPanel'));
      // Kamera a sèlman nan meni + la.
      expect(page, contains("salonT('cameraPhoto')"));
      expect(page, contains("salonT('cameraVideo')"));
    });

    test('ranje Pwofil la louvri SalonsPage ak badj dedouble', () {
      final profile = File('lib/profile_page.dart').readAsStringSync();
      expect(profile, contains('const SalonsPage()'));
      expect(profile, contains('textUnreadRooms'));
      expect(profile, contains('vocalActive'));
      expect(profile, isNot(contains('VoiceRoomsPage()')));
    });
  });
}
