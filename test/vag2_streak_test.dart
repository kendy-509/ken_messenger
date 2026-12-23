import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/souvenir_page.dart';
import 'package:ken_messenger/streak_service.dart';

void main() {
  group('StreakLogic.streakAlive (jou Ayiti)', () {
    final today = DateTime.utc(2026, 12, 22, 15, 30);

    test('jodi a menm: vivan', () {
      expect(
        StreakLogic.streakAlive(DateTime.utc(2026, 12, 22, 0, 5), today),
        isTrue,
      );
    });

    test('yè: desann (1 jou san toude text = streak la tonbe)', () {
      expect(
        StreakLogic.streakAlive(DateTime.utc(2026, 12, 21), today),
        isFalse,
      );
    });

    test('avantyè (plis pase 1 jou rate): mouri', () {
      expect(
        StreakLogic.streakAlive(DateTime.utc(2026, 12, 20, 23, 59), today),
        isFalse,
      );
    });

    test('null: pa vivan', () {
      expect(StreakLogic.streakAlive(null, today), isFalse);
    });

    test('dat nan lavni (revèy pa dakò): vivan, pa pini', () {
      expect(
        StreakLogic.streakAlive(DateTime.utc(2026, 12, 23), today),
        isTrue,
      );
    });

    test('limit minwi Ayiti: 19:00 EST = minwi UTC pa chanje jou a', () {
      // 22 desanm 19:49 Ayiti = 23 desanm 00:49 UTC: toujou 22 an Ayiti.
      final eveningHaiti = DateTime.utc(2026, 12, 23, 0, 49);
      expect(StreakLogic.haitiDay(eveningHaiti), DateTime.utc(2026, 12, 22));
      expect(
        StreakLogic.streakAlive(DateTime.utc(2026, 12, 22), eveningHaiti),
        isTrue,
      );
      expect(
        StreakLogic.streakAlive(DateTime.utc(2026, 12, 21), eveningHaiti),
        isFalse,
      );
      expect(
        StreakLogic.streakAlive(DateTime.utc(2026, 12, 20), eveningHaiti),
        isFalse,
      );
    });

    test('haitiDay DST: ete UTC-4, ivè UTC-5', () {
      // 15 jiyè 03:30 UTC = 14 jiyè 23:30 EDT.
      expect(
        StreakLogic.haitiDay(DateTime.utc(2026, 7, 15, 3, 30)),
        DateTime.utc(2026, 7, 14),
      );
      // 15 janvye 04:30 UTC = 14 janvye 23:30 EST.
      expect(
        StreakLogic.haitiDay(DateTime.utc(2026, 1, 15, 4, 30)),
        DateTime.utc(2026, 1, 14),
      );
    });

    test('changement mwa/ane: 31 desanm → 1 janvye desann', () {
      expect(
        StreakLogic.streakAlive(
          DateTime.utc(2026, 12, 31),
          DateTime.utc(2027, 1, 1, 8),
        ),
        isFalse,
      );
      expect(
        StreakLogic.streakAlive(
          DateTime.utc(2026, 12, 30),
          DateTime.utc(2027, 1, 1, 8),
        ),
        isFalse,
      );
    });
  });

  group('StreakLogic.effectiveCount', () {
    // 17:00 UTC = 12:00 Ayiti menm jou a.
    final today = DateTime.utc(2026, 12, 22, 17);

    test('streak vivan (toude text jodi a): kantite a rete', () {
      expect(
        StreakLogic.effectiveCount(12, DateTime.utc(2026, 12, 22), today),
        12,
      );
    });

    test('streak mouri: 0 menm si sèvè a poko reset', () {
      expect(
        StreakLogic.effectiveCount(12, DateTime.utc(2026, 12, 19), today),
        0,
      );
    });

    test('REGRESYON foto Kendy: 19:49 Ayiti, streak UTC 2 → montre 1', () {
      // Premye jou yo pale: 22 desanm lokal. Apre 19:00 lokal, ansyen
      // trigger UTC a te konte 23 desanm epi monte streak la a 2.
      final now = DateTime.utc(2026, 12, 23, 0, 49); // 19:49 EST 22 des.
      expect(
        StreakLogic.effectiveCount(2, DateTime.utc(2026, 12, 23), now),
        1,
      );
      expect(
        StreakLogic.effectiveBest(2, 2, DateTime.utc(2026, 12, 23), now),
        1,
      );
      // Lè minwi lokal la pase tout bon, 2 a vin lejitim.
      final afterMidnight = DateTime.utc(2026, 12, 23, 5, 30);
      expect(
        StreakLogic.effectiveCount(
          2,
          DateTime.utc(2026, 12, 23),
          afterMidnight,
        ),
        2,
      );
      // Yon ansyen rekò lejitim (best > count) pa touche.
      expect(
        StreakLogic.effectiveBest(21, 2, DateTime.utc(2026, 12, 23), now),
        21,
      );
    });

    test('DESANN: tan pase san toude text → streak la tonbe a 0', () {
      // Dènye jou toude te text: 20 desanm. Streak te 5.
      final last = DateTime.utc(2026, 12, 20);
      // 21 desanm: 1 jou san toude text → li desann a 0 touswit,
      // li pa rete 5 pou tout tan.
      expect(
        StreakLogic.effectiveCount(5, last, DateTime.utc(2026, 12, 21, 17)),
        0,
      );
      expect(
        StreakLogic.effectiveCount(5, last, DateTime.utc(2026, 12, 22, 17)),
        0,
      );
      // Plis tan pase, li rete 0 (pa negatif, pa resisite).
      expect(
        StreakLogic.effectiveCount(5, last, DateTime.utc(2027, 1, 15, 17)),
        0,
      );
      // Rekò a rete jan l te ye a (best pa efase lè streak la tonbe).
      expect(StreakLogic.effectiveBest(5, 5, last, DateTime.utc(2027)), 5);
    });

    test('0 oswa negatif: 0', () {
      expect(StreakLogic.effectiveCount(0, today, today), 0);
      expect(StreakLogic.effectiveCount(-3, today, today), 0);
    });
  });

  group('StreakLogic.badgeVisible', () {
    test('Discussions: parèt apati 2 sèlman', () {
      expect(StreakLogic.badgeVisible(0), isFalse);
      expect(StreakLogic.badgeVisible(1), isFalse);
      expect(StreakLogic.badgeVisible(2), isTrue);
      expect(StreakLogic.badgeVisible(30), isTrue);
    });

    test('header chat: parèt depi 1', () {
      expect(StreakLogic.badgeVisible(0, inHeader: true), isFalse);
      expect(StreakLogic.badgeVisible(1, inHeader: true), isTrue);
      expect(StreakLogic.badgeVisible(2, inHeader: true), isTrue);
    });
  });

  group('StreakLogic fòma', () {
    test('formatCount kout', () {
      expect(StreakLogic.formatCount(0), '0');
      expect(StreakLogic.formatCount(999), '999');
      expect(StreakLogic.formatCount(1000), '1k');
      expect(StreakLogic.formatCount(1200), '1,2k');
      expect(StreakLogic.formatCount(1500000), '1,5M');
    });

    test('label badj la', () {
      expect(StreakLogic.label(12), '🔥 12');
    });

    test('formatDurationMs', () {
      expect(StreakLogic.formatDurationMs(0), '0:00');
      expect(StreakLogic.formatDurationMs(5000), '0:05');
      expect(StreakLogic.formatDurationMs(65000), '1:05');
      expect(StreakLogic.formatDurationMs(600000), '10:00');
    });

    test('formatDate + daysTogether', () {
      expect(StreakLogic.formatDate(DateTime(2026, 12, 5)), '05/12/2026');
      expect(
        StreakLogic.daysTogether(
          DateTime.utc(2026, 12, 22),
          DateTime.utc(2026, 12, 22),
        ),
        1,
      );
      expect(
        StreakLogic.daysTogether(
          DateTime.utc(2026, 12, 1),
          DateTime.utc(2026, 12, 22),
        ),
        22,
      );
      // Menm jou lokal, aswè: toujou 1 jou ansanm, pa 2.
      expect(
        StreakLogic.daysTogether(
          DateTime(2026, 12, 22, 10),
          DateTime(2026, 12, 22, 19, 49),
        ),
        1,
      );
    });

    test('parseDate: dat, timestamp, null, vid', () {
      expect(StreakLogic.parseDate('2026-12-22'), DateTime.utc(2026, 12, 22));
      expect(
        StreakLogic.parseDate('2026-12-22T10:00:00Z'),
        DateTime.utc(2026, 12, 22, 10),
      );
      expect(StreakLogic.parseDate(null), isNull);
      expect(StreakLogic.parseDate(''), isNull);
      expect(StreakLogic.parseDate('pa yon dat'), isNull);
    });
  });

  group('ConversationStreak.fromRow', () {
    test('liy sèvè konplè', () {
      final streak = ConversationStreak.fromRow({
        'conversation_id': 'c1',
        'streak_count': 7,
        'best_streak': 21,
        'last_active_date': '2026-12-22',
        'last_sender_a_date': '2026-12-22',
        'last_sender_b_date': '2026-12-21',
        'updated_at': '2026-12-22T10:00:00Z',
      });
      expect(streak.conversationId, 'c1');
      expect(streak.count, 7);
      expect(streak.best, 21);
      expect(streak.lastActiveDate, DateTime.utc(2026, 12, 22));
    });

    test('liy vid: zewo, pa crash', () {
      final streak = ConversationStreak.fromRow({});
      expect(streak.count, 0);
      expect(streak.best, 0);
      expect(streak.lastActiveDate, isNull);
      expect(streak.displayCount, 0);
    });
  });

  group('ConversationMemories.fromRpc', () {
    test('Map dirèk', () {
      final m = ConversationMemories.fromRpc({
        'first_message_at': '2026-11-01T12:00:00Z',
        'total_messages': 340,
        'total_voice': 25,
        'total_photos': 40,
      });
      expect(m.totalMessages, 340);
      expect(m.totalVoice, 25);
      expect(m.totalPhotos, 40);
      expect(m.firstMessageAt, isNotNull);
    });

    test('Lis ak yon Map (returns table)', () {
      final m = ConversationMemories.fromRpc([
        {'total_messages': 5, 'total_voice': 1, 'total_photos': 2},
      ]);
      expect(m.totalMessages, 5);
      expect(m.firstMessageAt, isNull);
    });

    test('null / vid: zewo, pa crash', () {
      expect(ConversationMemories.fromRpc(null).totalMessages, 0);
      expect(ConversationMemories.fromRpc([]).totalPhotos, 0);
    });
  });

  group('SouvenirGallery.fromRows (filtre sekirite)', () {
    Map<String, dynamic> row({
      required String id,
      required String kind,
      String? media = 'r2://chat/u1/x.jpg',
      Object? deleted,
      bool viewOnce = false,
      String created = '2026-12-22T10:00:00Z',
    }) =>
        {
          'id': id,
          'sender_id': 'u1',
          'kind': kind,
          'media_url': media,
          'duration_ms': 8000,
          'deleted_for_everyone_at': deleted,
          'view_once': viewOnce,
          'created_at': created,
        };

    test('foto + vokal sèlman; kapsil/efase/vue-unique deyò', () {
      final gallery = SouvenirGallery.fromRows([
        row(id: 'p1', kind: 'photo'),
        row(id: 'v1', kind: 'voice', media: 'r2://chat/u1/a.m4a'),
        row(id: 'cap', kind: 'capsule'),
        row(id: 'del', kind: 'photo', deleted: '2026-12-22T11:00:00Z'),
        row(id: 'vo', kind: 'photo', viewOnce: true),
        row(id: 'txt', kind: 'text', media: null),
        row(id: 'nomedia', kind: 'photo', media: ''),
      ]);
      expect(gallery.photos.map((p) => p.id), ['p1']);
      expect(gallery.voices.map((v) => v.id), ['v1']);
      expect(gallery.isEmpty, isFalse);
    });

    test('pi resan an premye', () {
      final gallery = SouvenirGallery.fromRows([
        row(id: 'old', kind: 'photo', created: '2026-12-01T10:00:00Z'),
        row(id: 'new', kind: 'photo', created: '2026-12-22T10:00:00Z'),
      ]);
      expect(gallery.photos.map((p) => p.id), ['new', 'old']);
    });

    test('vid: galri vid', () {
      expect(SouvenirGallery.fromRows([]).isEmpty, isTrue);
    });
  });

  group('StreakBadge widget', () {
    testWidgets('montre flanm + kantite, onTap mache', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: StreakBadge(count: 12, onTap: () => taps++),
            ),
          ),
        ),
      );
      expect(find.text('🔥'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      await tester.tap(find.byType(StreakBadge));
      expect(taps, 1);
      // Pulsasyon an an bouk: pa pumpAndSettle, nou retire widget la.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('compact: menm kontni, pi piti', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: StreakBadge(count: 1200, compact: true)),
        ),
      );
      expect(find.text('1,2k'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
