import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/report_service.dart';
import 'package:ken_messenger/salon_service.dart';

/// Pati B+C: idantite salon tèks (foto + non anlè premye bul
/// seri a), mini-fèy manm, Signaler kont/salon/mesaj.
void main() {
  SalonMessage msg(String id, String sender, {String kind = 'text'}) =>
      SalonMessage(
        id: id,
        salonId: 's1',
        senderId: sender,
        kind: kind,
        body: 'x',
        createdAt: DateTime(2026, 12, 28, 12),
      );

  group('Non manm anndan salon an', () {
    test('kontak anrejistre an premye, apre non pwofil, apre nimewo', () {
      expect(
        SalonLogic.memberDisplayName(
            savedName: 'Patricia', profileName: 'Pat', phone: '+50937000000'),
        'Patricia',
      );
      expect(
        SalonLogic.memberDisplayName(
            savedName: null, profileName: 'Pat', phone: '+50937000000'),
        'Pat',
      );
      expect(
        SalonLogic.memberDisplayName(
            savedName: '  ', profileName: '', phone: '+50937000000'),
        '+50937000000',
      );
      expect(
        SalonLogic.memberDisplayName(
            savedName: null, profileName: null, phone: ''),
        '',
      );
    });
  });

  group('Seri mesaj menm ekspeditè', () {
    test('foto/non sèlman anlè premye bul seri a', () {
      final all = [
        msg('1', 'a'),
        msg('2', 'a'),
        msg('3', 'b'),
        msg('4', 'b'),
        msg('5', 'a'),
      ];
      expect(
        [
          for (var i = 0; i < all.length; i++)
            SalonLogic.startsSenderRun(all, i)
        ],
        [true, false, true, false, true],
      );
    });

    test('mesaj sistèm kase seri a epi li pa gen antèt', () {
      final all = [
        msg('1', 'a'),
        msg('2', 'a', kind: 'system'),
        msg('3', 'a'),
      ];
      expect(SalonLogic.startsSenderRun(all, 0), isTrue);
      expect(SalonLogic.startsSenderRun(all, 1), isFalse);
      expect(SalonLogic.startsSenderRun(all, 2), isTrue);
      expect(SalonLogic.startsSenderRun(all, 9), isFalse);
      expect(SalonLogic.startsSenderRun(const [], 0), isFalse);
    });
  });

  group('ReportLogic', () {
    test('rezon yo gen kòd stab sèvè a', () {
      expect(ReportReason.values.map((r) => r.code),
          ['spam', 'harassment', 'impersonation', 'other']);
    });

    test('nòt opsyonèl: trim, vid = null, koupe a 1000', () {
      expect(ReportLogic.cleanDetails(null), isNull);
      expect(ReportLogic.cleanDetails('   '), isNull);
      expect(ReportLogic.cleanDetails('  bonjou  '), 'bonjou');
      expect(ReportLogic.cleanDetails('x' * 1500)!.length, 1000);
    });

    test('sib obligatwa: kont oswa salon', () {
      expect(ReportLogic.hasTarget(), isFalse);
      expect(ReportLogic.hasTarget(reportedUserId: 'u1'), isTrue);
      expect(ReportLogic.hasTarget(salonId: 's1'), isTrue);
      expect(ReportLogic.hasTarget(reportedUserId: ' ', salonId: ''), isFalse);
    });

    test('liy insert la pa janm pote reporter_id (sèvè a mete l)', () {
      final row = ReportLogic.buildRow(
        reason: ReportReason.spam,
        reportedUserId: 'u1',
        salonId: 's1',
        messageId: 'm1',
        details: ' nòt ',
      );
      expect(row.containsKey('reporter_id'), isFalse);
      expect(row['reported_user_id'], 'u1');
      expect(row['salon_id'], 's1');
      expect(row['message_id'], 'm1');
      expect(row['reason'], 'spam');
      expect(row['details'], 'nòt');
      final salonOnly =
          ReportLogic.buildRow(reason: ReportReason.other, salonId: 's1');
      expect(salonOnly['reported_user_id'], isNull);
      expect(salonOnly['message_id'], isNull);
      expect(salonOnly['details'], isNull);
    });

    test('erè limit sèvè a rekonèt', () {
      expect(
          ReportLogic.isRateLimited(Exception('report_rate_limited')), isTrue);
      expect(ReportLogic.isRateLimited(Exception('42501')), isFalse);
    });
  });

  group('Sous pati B+C', () {
    test('mini-fèy: prive, apèl vokal/videyo, pwofil, siyale, retire', () {
      final page = File('lib/salon_text_page.dart').readAsStringSync();
      expect(page, contains('showSalonMemberSheet'));
      expect(page, contains("salonT('salonWritePrivate')"));
      expect(page, contains("salonT('salonCallVoice')"));
      expect(page, contains("salonT('salonCallVideo')"));
      expect(page, contains("salonT('salonViewProfile')"));
      expect(page, contains("salonT('reportAccount')"));
      expect(page, contains("salonT('salonRemoveFromSalon')"));
      // Retire: kreyatè a sèlman nan mini-fèy la.
      expect(page, contains('_salon.createdBy == _myId'));
      // Apèl 1-a-1 ki egziste a, san modifye l.
      expect(page, contains('CallService.instance.startCall'));
      expect(page, contains('ChatPage('));
    });

    test('antèt seri a: foto + non, klik louvri mini-fèy la', () {
      final page = File('lib/salon_text_page.dart').readAsStringSync();
      expect(page, contains('SalonLogic.startsSenderRun(all, index)'));
      expect(page, contains('_showMemberProfile(message.senderId)'));
      expect(page, contains('member.salonLabel'));
    });

    test('Signaler ce salon nan meni ⋮ tèks + vokal', () {
      final text = File('lib/salon_text_page.dart').readAsStringSync();
      final voice = File('lib/voice_room_page.dart').readAsStringSync();
      expect(text, contains("ValueKey('salon-text-menu')"));
      expect(text, contains("salonT('reportSalon')"));
      expect(voice, contains("ValueKey('voice-room-menu')"));
      expect(voice, contains("salonT('reportSalon')"));
      expect(voice, contains('salonId: summary.room.id'));
    });

    test('long-press mesaj lòt moun: Signaler ce compte + message_id', () {
      final page = File('lib/salon_text_page.dart').readAsStringSync();
      expect(page, contains('messageId: message.id'));
      expect(page, contains('reportedUserId: message.senderId'));
    });

    test('sèvis la insert nan public.reports sèlman', () {
      final service = File('lib/report_service.dart').readAsStringSync();
      expect(service, contains(".from('reports')"));
      expect(service, contains('.insert('));
    });

    test('Trete kontak Akèy voye mesaj Support tankou salon', () {
      final admin = File('lib/admin_service.dart').readAsStringSync();
      // Kontak/Akèy (user_reports): RPC, pa senp update status.
      expect(admin, contains("rpc('admin_resolve_user_report'"));
      // Salon/gwoup/kont (public.reports): RPC ki egziste a.
      expect(admin, contains("rpc('admin_resolve_report'"));
    });
  });
}
