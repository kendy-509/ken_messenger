import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/ken_features.dart';
import 'package:ken_messenger/ken_motion.dart';

ChatMessage _msg({
  required String kind,
  required String body,
  String? mediaUrl,
  bool mine = false,
}) {
  return ChatMessage(
    id: 'm-$kind-${mine ? 'me' : 'other'}',
    conversationId: 'c1',
    senderId: mine ? 'me' : 'other',
    kind: kind,
    body: body,
    mediaUrl: mediaUrl,
    mediaStartMs: 0,
    durationMs: 0,
    replyToId: null,
    deliveredAt: null,
    readAt: null,
    createdAt: DateTime(2026, 12, 31, 12),
  );
}

Widget _bubble(ChatMessage m, {required bool mine, bool dark = false}) {
  return MaterialApp(
    // Tèm app la toujou sombre (main.dart): san koulè eksplisit,
    // tèks kat lòt moun lan ta blan sou kat blan.
    theme: ThemeData(
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(),
    ),
    home: Scaffold(
      body: ChatBubble(
        dark: dark,
        message: m,
        mine: mine,
        otherOnline: false,
        showAvatar: false,
        otherName: 'Lòt',
        otherPhotoUrl: null,
        replyPreview: '',
        onTap: () {},
        onLongPress: () {},
      ),
    ),
  );
}

void main() {
  testWidgets('scratch foto (media_url) rann anba voile grate a',
      (tester) async {
    await tester.pumpWidget(_bubble(
      _msg(
        kind: 'scratch',
        body: '{"v":1,"text":"Sipriz !"}',
        mediaUrl: 'r2://chat/sipriz.jpg',
      ),
      mine: false,
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(ScratchReveal), findsOneWidget);
    expect(find.text('Gratter pou wè ✨'), findsOneWidget);
    // Se pa kat tèks la: foto a dwe la anba voile la.
    expect(find.byType(KenScratchCard), findsNothing);
  });

  testWidgets('scratch tèks san media_url rete kat tèks la', (tester) async {
    await tester.pumpWidget(_bubble(
      _msg(kind: 'scratch', body: '{"v":1,"text":"Sekre"}'),
      mine: false,
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(KenScratchCard), findsOneWidget);
  });

  testWidgets(
      'kat kind lòt moun lan: tèks nwa (pa blan sou blan), pa m blan',
      (tester) async {
    await tester.pumpWidget(_bubble(
      _msg(kind: 'letter', body: '{"v":1,"text":"Bonjou"}'),
      mine: false,
      dark: true,
    ));
    await tester.pump(const Duration(milliseconds: 100));
    final otherStyle = tester.widget<DefaultTextStyle>(
      find
          .ancestor(
            of: find.byType(KenLetterCard),
            matching: find.byType(DefaultTextStyle),
          )
          .first,
    );
    expect(otherStyle.style.color, const Color(0xFF111114));

    await tester.pumpWidget(_bubble(
      _msg(kind: 'letter', body: '{"v":1,"text":"Bonjou"}', mine: true),
      mine: true,
    ));
    await tester.pump(const Duration(milliseconds: 100));
    final mineStyle = tester.widget<DefaultTextStyle>(
      find
          .ancestor(
            of: find.byType(KenLetterCard),
            matching: find.byType(DefaultTextStyle),
          )
          .first,
    );
    expect(mineStyle.style.color, Colors.white);
  });
}
