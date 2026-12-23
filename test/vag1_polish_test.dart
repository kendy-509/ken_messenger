import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/contacts_page.dart';
import 'package:ken_messenger/shell_page.dart';

ChatMessage _msg({
  String body = 'Bonjou baz',
  String senderId = 'other',
  bool deleted = false,
}) {
  return ChatMessage(
    id: 'm1',
    conversationId: 'c1',
    senderId: senderId,
    kind: 'text',
    body: body,
    mediaUrl: null,
    mediaStartMs: 0,
    durationMs: 0,
    replyToId: null,
    statusText: null,
    deliveredAt: null,
    readAt: null,
    createdAt: DateTime(2026, 12, 22, 9),
    deletedForEveryone: deleted,
    reactions: const [],
  );
}

ConversationSummary _summary(ChatMessage? last) {
  return ConversationSummary(
    conversationId: 'c1',
    otherId: 'other',
    otherName: 'Patricia',
    otherPhone: '+50912345678',
    otherPhotoUrl: null,
    lastMessage: last,
    unreadCount: 0,
    lastMessageAt: DateTime(2026, 12, 22, 9),
  );
}

void main() {
  setUp(() => AppSettings.instance.language.value = 'fr');
  tearDown(() => AppSettings.instance.language.value = 'fr');

  group('chatPreview (Vag 1 #1 Polish)', () {
    test('san mesaj: aksyon an, pa nimewo a', () {
      final preview = chatPreview(_summary(null));
      expect(preview, 'Envoyer un message');
      expect(preview.contains('+50912345678'), isFalse);
    });

    test('san mesaj an kreyòl: aksyon tradui a', () {
      AppSettings.instance.language.value = 'ht';
      expect(chatPreview(_summary(null)), 'Voye yon mesaj');
    });

    test('ak mesaj: kò mesaj la rete aperçu a', () {
      expect(chatPreview(_summary(_msg())), 'Bonjou baz');
    });

    test('mesaj siprime: eta siprime a rete, san kontni', () {
      final preview = chatPreview(_summary(_msg(body: 'sekre').tombstone()));
      expect(preview, 'Ce message a été supprimé');
      expect(preview.contains('sekre'), isFalse);
    });
  });

  group('PersonTile subtitle (Vag 1 #1 Polish)', () {
    Future<void> pumpTile(
      WidgetTester tester, {
      required String name,
      String? subtitle,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PersonTile(
              dark: false,
              name: name,
              phone: '+50912345678',
              subtitle: subtitle,
            ),
          ),
        ),
      );
    }

    testWidgets('kontak san diskisyon: aksyon an, nimewo a pa reparèt', (
      tester,
    ) async {
      await pumpTile(tester, name: 'Patricia', subtitle: 'Envoyer un message');
      expect(find.text('Patricia'), findsOneWidget);
      expect(find.text('Envoyer un message'), findsOneWidget);
      expect(find.text('+50912345678'), findsNothing);
    });

    testWidgets('lis kontak/rechèch san subtitle: nimewo a rete nòmal', (
      tester,
    ) async {
      await pumpTile(tester, name: 'Patricia');
      expect(find.text('Patricia'), findsOneWidget);
      expect(find.text('+50912345678'), findsOneWidget);
    });

    testWidgets('nimewo pa anrejistre san subtitle: fallback la rete', (
      tester,
    ) async {
      await pumpTile(tester, name: '+50912345678');
      // Nimewo a kòm tit (règ WhatsApp), « non enregistré » anba l:
      // yon sèl fwa, pa double.
      expect(find.text('+50912345678'), findsOneWidget);
      expect(find.text('Numéro non enregistré'), findsOneWidget);
    });

    testWidgets('nimewo sèlman: avatar person, pa +', (tester) async {
      await pumpTile(tester, name: '+50912345678');
      expect(find.byIcon(Icons.person_rounded), findsOneWidget);
      expect(find.text('+'), findsNothing);
    });

    testWidgets('badj poko li pa kole sou aperçu a', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PersonTile(
              dark: false,
              name: 'Marcelin Anavel',
              phone: '+50912345678',
              subtitle: 'Message vocal',
              trailingTime: '8h44',
              badgeCount: 3,
            ),
          ),
        ),
      );
      final subtitleRight = tester.getTopRight(find.text('Message vocal')).dx;
      final badgeLeft = tester.getTopLeft(find.text('3')).dx;
      expect(badgeLeft - subtitleRight, greaterThanOrEqualTo(8));
    });
  });

  group('ListTopFade (Vag 1 #1 Polish)', () {
    testWidgets('ShaderMask dstIn, wotè fade la, lis la defile toujou', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListTopFade(
              height: 20,
              child: ListView.builder(
                controller: controller,
                itemCount: 30,
                itemBuilder: (_, i) =>
                    SizedBox(height: 60, child: Text('kat $i')),
              ),
            ),
          ),
        ),
      );

      final fade = tester.widget<ListTopFade>(find.byType(ListTopFade));
      expect(fade.height, 20);
      final mask = tester.widget<ShaderMask>(find.byType(ShaderMask));
      expect(mask.blendMode, BlendMode.dstIn);
      // Premye kat la vizib lè lis la anwo nèt.
      expect(find.text('kat 0'), findsOneWidget);

      // Fade la pa bloke scroll la.
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(0));
      expect(find.text('kat 0'), findsNothing);
    });
  });
}
