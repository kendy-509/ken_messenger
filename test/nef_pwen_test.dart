import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/status_page.dart';
import 'package:ken_messenger/voice_bubble_overlay.dart';
import 'package:ken_messenger/voice_player_service.dart';

ChatMessage _msg({
  String id = 'm1',
  String kind = 'text',
  String body = 'Bonjour',
  bool mine = false,
  bool viewOnce = false,
  bool opened = false,
  bool forwarded = false,
  bool deleted = false,
}) {
  return ChatMessage(
    id: id,
    conversationId: 'c1',
    senderId: mine ? 'me' : 'other',
    kind: kind,
    body: body,
    mediaUrl: kind == 'photo' ? 'https://example.com/p.jpg' : null,
    mediaStartMs: 0,
    durationMs: kind == 'document' ? 2048 : 5000,
    replyToId: null,
    deliveredAt: null,
    readAt: null,
    createdAt: DateTime(2026, 12, 21, 6, 0),
    viewOnce: viewOnce,
    viewOnceOpenedAt: opened ? DateTime(2026, 12, 21, 6, 5) : null,
    forwarded: forwarded,
    deletedForEveryone: deleted,
  );
}

Widget _bubble(ChatMessage message, {bool mine = false, String highlight = ''}) {
  return MaterialApp(
    home: Scaffold(
      body: ChatBubble(
        dark: false,
        message: message,
        mine: mine,
        otherOnline: false,
        showAvatar: false,
        otherName: 'Kouz',
        otherPhotoUrl: null,
        replyPreview: '',
        highlight: highlight,
        otherId: 'other',
        otherPhone: '+50900000000',
        onTap: () {},
        onLongPress: () {},
      ),
    ),
  );
}

void main() {
  setUp(() {
    AppSettings.instance.language.value = 'fr';
    VoicePlayerService.instance.state.value = const VoicePlaybackState();
    VoicePlayerService.instance.openConversationId.value = null;
  });

  test('pwen 3: kat kontak kode/dekode', () {
    final body = encodeContactCard(
      name: 'Manmi Maryse',
      phone: '+50911111111',
      profileId: 'u1',
    );
    final card = decodeContactCard(body);
    expect(card?.name, 'Manmi Maryse');
    expect(card?.phone, '+50911111111');
    expect(card?.profileId, 'u1');
    expect(decodeContactCard('pa json'), isNull);
  });

  test('pwen 4: apel manke kode/dekode', () {
    expect(missedCallIsVideo(encodeMissedCall(true)), isTrue);
    expect(missedCallIsVideo(encodeMissedCall(false)), isFalse);
  });

  test('pwen 6: rechech anndan mesaj yo', () {
    final messages = [
      _msg(id: '1', body: 'Pri a se 500 goud'),
      _msg(id: '2', body: 'Bonjour Kouz'),
      _msg(id: '3', body: '500 efase', deleted: true),
      _msg(
        id: '4',
        kind: 'contact',
        body: encodeContactCard(name: 'Maryse', phone: '+5091'),
      ),
    ];
    expect(searchChatMessages(messages, '500').map((m) => m.id), ['1']);
    expect(searchChatMessages(messages, 'maryse').map((m) => m.id), ['4']);
    expect(searchChatMessages(messages, '  '), isEmpty);
  });

  test('pwen 7: dokiman limit 10 Mo', () {
    expect(documentWithinLimit(10 * 1024 * 1024), isTrue);
    expect(documentWithinLimit(10 * 1024 * 1024 + 1), isFalse);
    expect(documentWithinLimit(0), isFalse);
    expect(documentContentType('pdf'), 'application/pdf');
  });

  test('pwen 5+9: forwarded/viewOnce pase nan row a', () {
    final message = _msg(viewOnce: true, forwarded: true, kind: 'photo');
    final parsed = ChatMessage.fromRow(message.toRow());
    expect(parsed.viewOnce, isTrue);
    expect(parsed.forwarded, isTrue);
    expect(parsed.isViewOnceOpened, isFalse);
    final opened = ChatMessage.fromRow(
      _msg(viewOnce: true, opened: true, kind: 'photo').toRow(),
    );
    expect(opened.isViewOnceOpened, isTrue);
  });

  testWidgets('pwen 1: bul voice anle, X anba femen l', (tester) async {
    final service = VoicePlayerService.instance;
    service.openConversationId.value = null;
    service.state.value = const VoicePlaybackState(
      messageId: 'v1',
      playing: true,
      progress: 0.4,
      conversationId: 'c1',
      label: 'Kouz',
      durationMs: 10000,
    );
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: VoiceBubbleOverlay())),
    );
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.byKey(const ValueKey('voice-bubble-overlay')), findsOneWidget);
    expect(find.text('Kouz'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('voice-bubble-close')));
    await tester.pump();
    expect(service.state.value.messageId, isNull);
  });

  testWidgets('pwen 1: bul la kache anndan diskisyon voice la',
      (tester) async {
    final service = VoicePlayerService.instance;
    service.openConversationId.value = 'c1';
    service.state.value = const VoicePlaybackState(
      messageId: 'v1',
      playing: true,
      conversationId: 'c1',
      durationMs: 10000,
    );
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: VoiceBubbleOverlay())),
    );
    await tester.pump(const Duration(milliseconds: 450));
    final opacity = tester.widget<AnimatedOpacity>(
      find.byType(AnimatedOpacity),
    );
    expect(opacity.opacity, 0);
  });

  testWidgets('pwen 3: kat kontak non/nimewo/bouton yo', (tester) async {
    await tester.pumpWidget(_bubble(_msg(
      kind: 'contact',
      body: encodeContactCard(name: 'Maryse', phone: '+50911111111'),
    )));
    expect(find.text('Maryse'), findsOneWidget);
    expect(find.text('+50911111111'), findsOneWidget);
    expect(find.byKey(const ValueKey('contact-card-save')), findsOneWidget);
    expect(find.byKey(const ValueKey('contact-card-message')), findsOneWidget);
  });

  testWidgets('pwen 4: apel manke + rele anko', (tester) async {
    await tester.pumpWidget(_bubble(_msg(kind: 'missed_call', body: 'video')));
    expect(find.text('Appel vidéo manqué'), findsOneWidget);
    expect(find.byKey(const ValueKey('missed-call-back')), findsOneWidget);
  });

  testWidgets('pwen 5: mak transfere a', (tester) async {
    await tester.pumpWidget(_bubble(_msg(forwarded: true)));
    expect(find.text('Transféré'), findsOneWidget);
  });

  testWidgets('pwen 7: kat dokiman an', (tester) async {
    await tester.pumpWidget(
      _bubble(_msg(kind: 'document', body: 'leson.pdf')),
    );
    expect(find.text('leson.pdf'), findsOneWidget);
    expect(find.byKey(const ValueKey('document-card')), findsOneWidget);
  });

  testWidgets('pwen 9: kat we-yon-sel-fwa + louvri deja', (tester) async {
    await tester.pumpWidget(
      _bubble(_msg(kind: 'photo', viewOnce: true)),
    );
    expect(find.byKey(const ValueKey('view-once-card')), findsOneWidget);
    expect(find.text('Vue unique'), findsOneWidget);
    await tester.pumpWidget(
      _bubble(_msg(kind: 'photo', viewOnce: true, opened: true)),
    );
    expect(find.text('Vue unique ouverte'), findsOneWidget);
  });

  testWidgets('pwen 8 presizyon: 3 koche aktivite an tan reyel',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: RealtimePrivacyPage(dark: false)),
    );
    expect(find.text('Présence en ligne'), findsOneWidget);
    expect(find.text('Message « Écrit… »'), findsOneWidget);
    expect(find.text('Enregistrement vocal'), findsOneWidget);
    expect(find.byKey(const ValueKey('privacy-show-online')), findsOneWidget);
    expect(find.byKey(const ValueKey('privacy-show-typing')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('privacy-show-recording')), findsOneWidget);
  });

  test('pwen 2+8: kadna anndan mesaj la, vi prive apre Masquer, '
      'Annuler rete kote li ye a', () {
    final chat = File('lib/chat_page.dart').readAsStringSync();
    expect(chat.contains('WidgetSpan'), isTrue);
    expect(chat.contains("t('protectedMessages')"), isTrue);
    final status = File('lib/status_page.dart').readAsStringSync();
    final masquer = status.indexOf("title: t('hideStatusFrom')");
    final privacy = status.indexOf("title: t('privacySettings')");
    final cancel = status.indexOf("t('cancel')");
    expect(masquer, greaterThan(0));
    expect(privacy, greaterThan(masquer));
    expect(cancel, greaterThan(privacy));
    // Annuler: menm bouton an, menm gwose, anba fey la.
    expect(status.contains('width: 190'), isTrue);
    expect(status.contains('height: 54'), isTrue);
    final service = File('lib/chat_service.dart').readAsStringSync();
    expect(service.contains("privacy_show_typing"), isTrue);
    expect(service.contains("privacy_show_recording"), isTrue);
    expect(service.contains("privacy_hide_online"), isTrue);
  });
}
