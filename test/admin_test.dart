import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/admin_service.dart';
import 'package:ken_messenger/admin_widgets.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/status_service.dart';

void main() {
  group('Badj admin lan', () {
    testWidgets('non admin: badj + tit Admin parèt', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdminNameRow(
              name: 'Kendy',
              isAdmin: true,
              style: TextStyle(fontSize: 16),
            ),
          ),
        ),
      );
      expect(find.text('Kendy'), findsOneWidget);
      expect(find.byType(AdminBadge), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);
    });

    testWidgets('moun nòmal: okenn badj, okenn tit', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AdminNameRow(
              name: 'Patoo',
              isAdmin: false,
              style: TextStyle(fontSize: 16),
            ),
          ),
        ),
      );
      expect(find.text('Patoo'), findsOneWidget);
      expect(find.byType(AdminBadge), findsNothing);
      expect(find.text('Admin'), findsNothing);
    });

    testWidgets('Support la se sèk blan plat 42 san etikèt', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SupportButton(dark: false, onTap: () {}),
          ),
        ),
      );
      await tester.pump();
      expect(find.byIcon(Icons.support_agent_rounded), findsOneWidget);
      expect(find.text('Support'), findsNothing);
      final icon = tester.widget<Icon>(
        find.byIcon(Icons.support_agent_rounded),
      );
      expect(icon.color, Colors.black);
      final circle = find
          .ancestor(
            of: find.byIcon(Icons.support_agent_rounded),
            matching: find.byType(Container),
          )
          .first;
      expect(tester.getSize(circle), const Size(42, 42));
    });
  });

  group('Rezime diskisyon ak admin', () {
    test('otherIsAdmin soti nan id admin sèvè yo', () {
      final summaries = buildSummaries(
        conversationRows: [
          {
            'id': 'c1',
            'user_low': 'me',
            'user_high': 'admin1',
            'last_message_at': '2026-12-16T10:00:00Z',
          },
          {
            'id': 'c2',
            'user_low': 'me',
            'user_high': 'other1',
            'last_message_at': '2026-12-16T11:00:00Z',
          },
        ],
        messageRows: const [],
        deletedForMeIds: const {},
        profilesById: {
          'admin1': {'id': 'admin1', 'phone': '+50911111111'},
          'other1': {'id': 'other1', 'phone': '+50922222222'},
        },
        myId: 'me',
        adminIds: const {'admin1'},
      );
      final byOther = {for (final s in summaries) s.otherId: s};
      expect(byOther['admin1']!.otherIsAdmin, isTrue);
      expect(byOther['other1']!.otherIsAdmin, isFalse);
    });

    test('kach la kenbe otherIsAdmin', () {
      final summary = ConversationSummary(
        conversationId: 'c1',
        otherId: 'admin1',
        otherName: 'Kendy',
        otherPhone: '+50911111111',
        otherPhotoUrl: null,
        lastMessage: null,
        unreadCount: 0,
        lastMessageAt: DateTime(2026, 12, 16),
        otherIsAdmin: true,
      );
      final restored = ConversationSummary.fromJson(summary.toJson());
      expect(restored.otherIsAdmin, isTrue);
    });
  });

  group('Statut admin lan', () {
    test('sèk lò: ownerIsAdmin vre pou admin, fo pou lòt', () {
      StatusItem item(String owner) => StatusItem(
            id: 's-$owner',
            ownerId: owner,
            ownerName: owner,
            ownerPhone: '+50900000000',
            ownerPhotoUrl: null,
            kind: 'text',
            textContent: 'Bonjou',
            textColor: 0xFF111114,
            bgIndex: 0,
            mediaUrl: null,
            mediaStartMs: 0,
            durationMs: 5000,
            createdAt: DateTime(2026, 12, 16, 10),
            expiresAt: DateTime(2026, 12, 17, 10),
          );
      final groups = groupStatuses(
        [item('admin1'), item('other1')],
        const {},
        'me',
        now: DateTime(2026, 12, 16, 12),
        adminIds: const {'admin1'},
      );
      final byOwner = {for (final g in groups) g.ownerId: g};
      expect(byOwner['admin1']!.ownerIsAdmin, isTrue);
      expect(byOwner['other1']!.ownerIsAdmin, isFalse);
    });
  });

  group('Anons + estatistik', () {
    test('Announcement.fromRow', () {
      final a = Announcement.fromRow({
        'id': 'a1',
        'author_id': 'admin1',
        'title': 'Tit',
        'body': 'Mesaj',
        'created_at': '2026-12-16T10:00:00Z',
      });
      expect(a.title, 'Tit');
      expect(a.body, 'Mesaj');
    });

    test('SalonReport.fromRow: pending defò, rezon tradui', () {
      final r = SalonReport.fromRow({
        'id': 'r1',
        'reporter_id': 'u1',
        'reported_user_id': 'u2',
        'salon_id': 's1',
        'message_id': 'm1',
        'reason': 'harassment',
        'details': 'detay',
        'created_at': '2026-12-28T22:00:00Z',
      });
      expect(r.isPending, isTrue);
      expect(r.reasonLabelKey, 'reportReasonHarassment');
      expect(r.details, 'detay');
      final done = SalonReport.fromRow({
        'id': 'r2',
        'reporter_id': 'u1',
        'salon_id': 's1',
        'reason': 'spam',
        'status': 'resolved',
        'admin_note': 'trete',
        'created_at': '2026-12-28T22:00:00Z',
      });
      expect(done.isPending, isFalse);
      expect(done.adminNote, 'trete');
    });

    test('netwayaj: sèlman rapò trete seleksyone yo efase', () {
      SalonReport salon(String id, String status) => SalonReport(
            id: id,
            reporterId: 'u1',
            reason: 'spam',
            status: status,
            createdAt: DateTime(2026, 12, 28),
          );
      final salons = [
        salon('a', 'pending'),
        salon('b', 'resolved'),
        salon('c', 'resolved'),
      ];
      expect(salonCleanupIds(salons, {'a', 'b'}), ['b']);
      expect(salonCleanupIds(salons, {'b', 'c'}), ['b', 'c']);
      expect(salonCleanupIds(salons, <String>{}), isEmpty);

      UserReport user(String id, String status) => UserReport(
            id: id,
            reporterId: 'u1',
            reportedId: 'u2',
            reason: 'spam',
            status: status,
            createdAt: DateTime(2026, 12, 28),
          );
      final users = [user('x', 'open'), user('y', 'resolved')];
      expect(userCleanupIds(users, {'x', 'y'}), ['y']);
    });

    test('netwayaj Support: kache jous nouvo mesaj', () {
      final hiddenAt = DateTime(2026, 12, 28, 21, 40);
      expect(supportCleanupHidden(DateTime(2026, 12, 28, 21, 30), hiddenAt),
          isTrue);
      expect(supportCleanupHidden(DateTime(2026, 12, 28, 21, 41), hiddenAt),
          isFalse);
      expect(
          supportCleanupHidden(DateTime(2026, 12, 28, 21, 30), null), isFalse);
    });

    test('AdminStats.fromJson', () {
      final stats = AdminStats.fromJson({
        'users': 12,
        'new_today': 2,
        'new_week': 5,
        'open_reports': 1,
        'banned': 0,
        'announcements': 3,
        'support_conversations': 4,
      });
      expect(stats.users, 12);
      expect(stats.openReports, 1);
      expect(stats.supportConversations, 4);
    });
  });
}
