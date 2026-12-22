import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/souvenir_page.dart';
import 'package:ken_messenger/streak_service.dart';

void main() {
  group('StreakLogic.streakAlive (jou UTC)', () {
    final today = DateTime.utc(2026, 12, 22, 15, 30);

    test('jodi a menm: vivan', () {
      expect(
        StreakLogic.streakAlive(DateTime.utc(2026, 12, 22, 0, 5), today),
        isTrue,
      );
    });

    test('yè: vivan (yo gen jodi a pou kenbe l)', () {
      expect(
        StreakLogic.streakAlive(DateTime.utc(2026, 12, 21, 23, 59), today),
        isTrue,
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

    test('limit minwi UTC: 23:59 yè vs 00:01 jodi a = 1 jou', () {
      expect(
        StreakLogic.streakAlive(
          DateTime.utc(2026, 12, 21, 23, 59),
          DateTime.utc(2026, 12, 22, 0, 1),
        ),
        isTrue,
      );
      expect(
        StreakLogic.streakAlive(
          DateTime.utc(2026, 12, 20, 23, 59),
          DateTime.utc(2026, 12, 22, 0, 1),
        ),
        isFalse,
      );
    });

    test('changement mwa/ane: 31 desanm → 1 janvye vivan', () {
      expect(
        StreakLogic.streakAlive(
          DateTime.utc(2026, 12, 31),
          DateTime.utc(2027, 1, 1, 8),
        ),
        isTrue,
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
    final today = DateTime.utc(2026, 12, 22);

    test('streak vivan: kantite a rete', () {
      expect(
        StreakLogic.effectiveCount(12, DateTime.utc(2026, 12, 21), today),
        12,
      );
    });

    test('streak mouri: 0 menm si sèvè a poko reset', () {
      expect(
        StreakLogic.effectiveCount(12, DateTime.utc(2026, 12, 19), today),
        0,
      );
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
    });

    test('parseDate: dat, timestamp, null, vid', () {
      expect(StreakLogic.parseDate('2026-12-22'), DateTime(2026, 12, 22));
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
      expect(streak.lastActiveDate, DateTime(2026, 12, 22));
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
