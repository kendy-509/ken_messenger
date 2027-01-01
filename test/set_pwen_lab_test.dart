import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/home_badge_logic.dart';
import 'package:ken_messenger/ken_features.dart';
import 'package:ken_messenger/profile_page.dart';

ChatMessage _msg({String kind = 'text', String body = 'Baz'}) => ChatMessage(
      id: 'm1',
      conversationId: 'c1',
      senderId: 'me',
      kind: kind,
      body: body,
      mediaUrl: null,
      mediaStartMs: 0,
      durationMs: kind == 'voice' ? 5000 : 0,
      replyToId: null,
      deliveredAt: null,
      readAt: null,
      createdAt: DateTime(2027, 1, 1, 8, 16),
    );

Widget _bubble(ChatMessage m) => MaterialApp(
      home: Scaffold(
        body: ChatBubble(
          dark: false,
          message: m,
          mine: true,
          otherOnline: true,
          showAvatar: false,
          otherName: 'Kouz',
          otherPhotoUrl: null,
          replyPreview: '',
          onTap: () {},
          onLongPress: () {},
        ),
      ),
    );

void main() {
  testWidgets('7 pwen #4: ti mo kout la sere bul la, pa tout lajè',
      (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_bubble(_msg()));
    await tester.pump();
    final size = tester.getSize(find.byType(AnimatedContainer).first);
    // Anvan koreksyon an: 0.76 * 390 = 296. Kounya ti mo a sere.
    expect(size.width, lessThan(160));
    expect(find.text('Baz'), findsOneWidget);
  });

  testWidgets('7 pwen #4: bul vwa a sere sou 210 + padding yo',
      (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_bubble(_msg(kind: 'voice', body: '')));
    await tester.pump();
    final size = tester.getSize(find.byType(AnimatedContainer).first);
    expect(size.width, lessThan(260));
  });

  test('7 pwen #3: label Aura none/null = Aucune, bleu = Bleu', () {
    expect(kenAuraLabel(null), isNot(contains('Choisir')));
    expect(kenAuraLabel('none'), kenAuraLabel(null));
    expect(kenAuraLabel('bleu'), isNot(kenAuraLabel('violet')));
    expect(kenAuraColors['none'], isNull);
  });

  test('7 pwen #6: papòt rapèl espas la', () {
    expect(shouldShowStorageReminder(0), isFalse);
    expect(shouldShowStorageReminder(storageReminderThresholdBytes - 1),
        isFalse);
    expect(shouldShowStorageReminder(storageReminderThresholdBytes), isTrue);
  });

  test('7 pwen #2: efasman pa moun, okenn mesaj efase pa reparèt', () {
    final cutoff = DateTime.utc(2027, 1, 1, 9, 48);
    // Sèlman mesaj anvan cutoff la efase; nouvo mesaj apre a rete.
    final ids = kenClearIdsBefore([
      (id: 'a', createdAt: DateTime.utc(2027, 1, 1, 9, 0)),
      (id: 'b', createdAt: cutoff),
      (id: 'nouvo', createdAt: DateTime.utc(2027, 1, 1, 9, 49)),
    ], cutoff);
    expect(ids, ['a', 'b']);
    // Anti-resirèksyon kach/resync: mesaj efase yo filtre, nouvo a rete.
    final msgs = [
      _msg(),
      ChatMessage(
        id: 'nouvo', conversationId: 'c1', senderId: 'lot', kind: 'text',
        body: 'Apre', mediaUrl: null, mediaStartMs: 0, durationMs: 0,
        replyToId: null, deliveredAt: null, readAt: null,
        createdAt: DateTime(2027, 1, 1, 9, 49),
      ),
    ];
    final visible = kenWithoutDeletedForMe(msgs, {'m1', 'a', 'b'});
    expect(visible.map((m) => m.id), ['nouvo']);
    // Pakè verifikasyon: chak id dwe konfime sou sèvè a.
    expect(kenClearChunkVerified(['a', 'b'], ['b', 'a', 'x']), isTrue);
    expect(kenClearChunkVerified(['a', 'b'], ['a']), isFalse);
  });

  test('pwen 8: tit anlè a swiv seksyon Profil la', () {
    // Anyen poko pase anba chan anlè a: tit Profil la rete.
    expect(kenProfileSectionIndex([300, 600, 900], 72), -1);
    // Administration pase: li pran plas la.
    expect(kenProfileSectionIndex([60, 600, 900], 72), 0);
    // Profil & Voix pase apre: li pran plas la.
    expect(kenProfileSectionIndex([-200, 50, 900], 72), 1);
    // Seksyon absan (pa admin) pa kase anyen.
    expect(kenProfileSectionIndex([null, 50, 900], 72), 1);
    // Retounen anlè: tit Profil la reparèt.
    expect(kenProfileSectionIndex([300, 600, 900], 72), -1);
  });
}
