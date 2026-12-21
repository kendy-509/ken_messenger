import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/chat_service.dart';

ChatMessage _msg(
    {required bool mine, String kind = 'photo', bool opened = false}) {
  return ChatMessage(
    id: 'm1',
    conversationId: 'c1',
    senderId: mine ? 'me' : 'other',
    kind: kind,
    body: '',
    mediaUrl: 'https://example.com/p.jpg',
    mediaStartMs: 0,
    durationMs: 5000,
    replyToId: null,
    deliveredAt: null,
    readAt: null,
    createdAt: DateTime(2026, 12, 21, 8, 0),
    viewOnce: true,
    viewOnceOpenedAt: opened ? DateTime(2026, 12, 21, 8, 5) : null,
  );
}

Widget _bubble(ChatMessage message, {required bool mine}) {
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
        highlight: '',
        otherId: 'other',
        otherPhone: '+50900000000',
        onTap: () {},
        onLongPress: () {},
      ),
    ),
  );
}

void main() {
  setUp(() => AppSettings.instance.language.value = 'fr');

  testWidgets('vue unique: foto a pa paret ni pou voye ni pou resevwa',
      (tester) async {
    for (final mine in [true, false]) {
      await tester.pumpWidget(_bubble(_msg(mine: mine), mine: mine));
      expect(find.byKey(const ValueKey('view-once-card')), findsOneWidget);
      expect(find.text('Vue unique'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    }
    await tester.pumpWidget(
      _bubble(_msg(mine: false, kind: 'video'), mine: false),
    );
    expect(find.byKey(const ValueKey('view-once-card')), findsOneWidget);
    await tester.pumpWidget(
      _bubble(_msg(mine: true, opened: true), mine: true),
    );
    expect(find.text('Vue unique ouverte'), findsOneWidget);
    expect(find.byKey(const ValueKey('view-once-card')), findsNothing);
  });

  test('kat kontak: JSON brit la vin kat, pa teks', () {
    final m = ChatMessage.fromRow({
      'id': 'm9',
      'conversation_id': 'c1',
      'sender_id': 'other',
      'kind': 'text',
      'body': encodeContactCard(name: 'Maryse', phone: '+50911111111'),
      'created_at': '2026-12-21T08:00:00Z',
    });
    expect(m.kind, 'contact');
    expect(decodeContactCard(m.body)?.name, 'Maryse');
  });

  test('transfere: lis kontak Ken Messenger + kreye diskisyon', () {
    final src = File('lib/chat_page.dart').readAsStringSync();
    final start = src.indexOf('Future<void> _forwardMessage');
    final seg = src.substring(start, src.indexOf('void _showPlusSheet'));
    expect(seg, contains('AuthService.instance.contactsStream()'));
    expect(seg, contains('conversationWith(entry.key)'));
    expect(seg, contains('forwardMessage('));
  });

  test('menu mesaj: opsyon yo konpak, deleteForEveryone la', () {
    final src = File('lib/chat_page.dart').readAsStringSync();
    final start = src.indexOf('void _showMessageActions');
    final seg = src.substring(start, src.indexOf('Future<void> _showEditMessageDialog', start));
    for (final key in [
      "t('reply')",
      "t('forward')",
      "t('editMessage')",
      "t('selectMessages')",
      "t('deleteForMe')",
      "t('deleteForEveryone')",
    ]) {
      expect(seg, contains(key), reason: key);
    }
    final sheet = src.substring(src.indexOf('class _SheetOption'));
    expect(sheet, contains('vertical: 10'));
    expect(sheet, contains('width: 38'));
  });

  test('banye vue unique: yon liy, teks net, pa koupe', () {
    final src = File('lib/chat_page.dart').readAsStringSync();
    final start = src.indexOf('class _ViewOnceOverlay');
    final seg = src.substring(start, src.indexOf('class _ChatVideoPage'));
    expect(seg, contains('FittedBox'));
    expect(seg, contains('softWrap: false'));
    expect(seg, isNot(contains('TextOverflow.ellipsis')));
    expect(seg, contains('right: 14'));
  });
}
