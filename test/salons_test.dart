import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/home_badge_logic.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/salon_service.dart';
import 'package:ken_messenger/voice_room_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
      expect(SalonService.instance.textUnreadMessages.value, isA<int>());
      expect(SalonService.instance.vocalActive.value, isA<bool>());
    });

    test('badj = sòm MESAJ poko li, pa kantite salon', () {
      // 2 salon: 3 + 4 mesaj poko li = badj 7 (pa 2).
      expect(SalonLogic.unreadMessagesTotal([3, 4]), 7);
      expect(SalonLogic.unreadMessagesTotal([0, 0]), 0);
      expect(SalonLogic.unreadMessagesTotal([5, -2, 1]), 6);
      expect(SalonLogic.unreadMessagesTotal(const []), 0);
      expect(badgeLabel(7), '7');
      expect(badgeLabel(150), '99+');
      expect(badgeLabel(0), isNull);
    });

    test('duration clamp: videyo 15000, vokal 120000, dokiman entak', () {
      expect(SalonLogic.clampDurationMs('video', 20000), 15000);
      expect(SalonLogic.clampDurationMs('video', 12000), 12000);
      expect(SalonLogic.clampDurationMs('voice', 999999), 120000);
      expect(SalonLogic.clampDurationMs('voice', 30000), 30000);
      // Dokiman: duration_ms = gwosè fichye, pa touche.
      expect(SalonLogic.clampDurationMs('document', 5000000), 5000000);
      expect(SalonLogic.clampDurationMs('video', -5), 0);
    });

    test('detay erè a pote kòd la pou UI a', () {
      expect(
        SalonLogic.errorDetailFor(
            const PostgrestException(message: 'refusé', code: '42501')),
        '42501: refusé',
      );
      expect(
        SalonLogic.errorDetailFor(
            StateError('r2 sign-put failed: salon not allowed')),
        'r2 sign-put failed: salon not allowed',
      );
      const ex = SalonException('Message non envoyé.',
          detail: '42501: refusé');
      expect(ex.detail, '42501: refusé');
    });

    test('kite définitivement: leave sesyon anvan si anndan', () {
      expect(
        VoiceRoomLogic.shouldLeaveSessionFirst(
            sessionRoomId: 'r1', roomId: 'r1'),
        isTrue,
      );
      expect(
        VoiceRoomLogic.shouldLeaveSessionFirst(
            sessionRoomId: 'r2', roomId: 'r1'),
        isFalse,
      );
      expect(
        VoiceRoomLogic.shouldLeaveSessionFirst(
            sessionRoomId: null, roomId: 'r1'),
        isFalse,
      );
      expect(VoiceRoomLogic.closesRoomAfterLeave(0), isTrue);
      expect(VoiceRoomLogic.closesRoomAfterLeave(2), isFalse);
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

    test('medya salon voye salon_id, erè yo logue ak kòd', () {
      final service = File('lib/salon_service.dart').readAsStringSync();
      final r2 = File('lib/r2_media_service.dart').readAsStringSync();
      expect(service, contains('salonId: salonId'));
      expect(r2, contains("'salon_id': salonId"));
      expect(service, contains("logError('salon-media-upload'"));
      expect(service, contains("logError('salon-send-insert'"));
      expect(service, contains('clampDurationMs(kind, durationMs)'));
    });

    test('listener global badj nan shell la', () {
      final shell = File('lib/shell_page.dart').readAsStringSync();
      final service = File('lib/salon_service.dart').readAsStringSync();
      expect(shell, contains('SalonService.instance.startGlobal()'));
      expect(shell, contains('SalonService.instance.stopGlobal()'));
      expect(service, contains("table: 'salon_messages'"));
      expect(service, contains("table: 'voice_room_members'"));
    });

    test('Localisation retire nan Salon Tèks sèlman, rete 1-a-1', () {
      final salonPage = File('lib/salon_text_page.dart').readAsStringSync();
      final chatPage = File('lib/chat_page.dart').readAsStringSync();
      expect(salonPage, isNot(contains("salonT('location')")));
      expect(salonPage, isNot(contains('Icons.location_on_rounded')));
      expect(chatPage, contains("t('location')"));
    });

    test('Réessayer kole bò ikòn wouj la + detay anba mesaj la', () {
      final page = File('lib/salon_text_page.dart').readAsStringSync();
      expect(page, contains("ValueKey('salon-retry-inline')"));
      expect(page, contains('message.errorDetail'));
    });

    test('kite définitivement: meni + long-press + RPC', () {
      final page = File('lib/voice_room_page.dart').readAsStringSync();
      final service =
          File('lib/voice_room_service.dart').readAsStringSync();
      expect(page, contains("ValueKey('salon-voice-menu')"));
      expect(page, contains('onLongPress: () => _confirmLeaveForever'));
      expect(page, contains('showSalonLeaveForeverDialog'));
      expect(service, contains("rpc('voice_room_leave_forever'"));
      expect(service, contains("'p_room_id': roomId"));
    });

    test('kontak transfere: encode/decode + mesaj kind contact', () {
      final body = encodeContactCard(
          name: 'Patricia Joseph', phone: '50937000000', profileId: 'u-pat');
      final card = decodeContactCard(body);
      expect(card?.name, 'Patricia Joseph');
      expect(card?.phone, '50937000000');
      expect(card?.profileId, 'u-pat');
      final msg = SalonMessage.fromRow({
        'id': 'm1',
        'salon_id': 's1',
        'sender_id': 'u-me',
        'kind': 'contact',
        'body': body,
        'media_url': 'r2://avatar/u-pat/photo.jpg',
        'duration_ms': 0,
        'created_at': '2026-12-27T12:00:00Z',
      });
      expect(msg?.kind, 'contact');
      expect(decodeContactCard(msg!.body)?.profileId, 'u-pat');
      // San foto: media_url null pa kase anyen.
      final noPhoto = SalonMessage.fromRow({
        'id': 'm2',
        'salon_id': 's1',
        'sender_id': 'u-me',
        'kind': 'contact',
        'body': body,
        'media_url': null,
        'duration_ms': 0,
        'created_at': '2026-12-27T12:00:00Z',
      });
      expect(noPhoto?.mediaUrl, isNull);
    });

    test('kontak: tape montre non/nimewo menm si pa manm salon an', () {
      final page = File('lib/salon_text_page.dart').readAsStringSync();
      expect(page, contains('fallbackName: card.name'));
      expect(page, contains('fallbackPhone: card.phone'));
      expect(page, contains("m.kind == 'contact'"));
      expect(page, contains("kind: 'contact'"));
    });

    test('seleksyon miltip kontak: salon + chat 1-a-1', () {
      final salonPage = File('lib/salon_text_page.dart').readAsStringSync();
      final chatPage = File('lib/chat_page.dart').readAsStringSync();
      expect(salonPage, contains("ValueKey('salon-contact-send-multi')"));
      expect(salonPage, contains('safeShowModalBottomSheet<List<SalonFriend>>'));
      expect(salonPage, contains('for (final contact in picked)'));
      expect(chatPage, contains("ValueKey('contact-send-multi')"));
      expect(chatPage, contains('for (final contact in picked)'));
      expect(chatPage, contains('_selected.values.toList()'));
    });

    test('ranje Pwofil la louvri SalonsPage ak badj dedouble', () {
      final profile = File('lib/profile_page.dart').readAsStringSync();
      expect(profile, contains('const SalonsPage()'));
      expect(profile, contains('textUnreadMessages'));
      expect(profile, contains('vocalActive'));
      expect(profile, isNot(contains('VoiceRoomsPage()')));
    });

    test('onglet Texte a toujou senkronize ak paj la (bug vocal)', () {
      final page = File('lib/salons_page.dart').readAsStringSync();
      // Animasyon koupe (Rezo fèb): sote dirèkteman sou paj la.
      expect(page, contains('duration == Duration.zero'));
      expect(page, contains('_pageController.jumpToPage(tab)'));
      // Animasyon koupe an wout: fòse paj la swiv onglet la.
      expect(page, contains('_pageController.jumpToPage(_tab)'));
    });
  });
}
