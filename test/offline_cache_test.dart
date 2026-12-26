import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/contacts_page.dart';
import 'package:ken_messenger/offline_cache.dart';

ChatMessage pendingMessage() => ChatMessage(
      id: '11111111-1111-4111-8111-111111111111',
      conversationId: 'conv-1',
      senderId: 'me',
      kind: 'text',
      body: 'Bonjou',
      mediaUrl: null,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: null,
      deliveredAt: null,
      readAt: null,
      createdAt: DateTime(2026, 12, 16, 6, 46),
      pending: true,
      reactions: const [(userId: 'other', emoji: '❤️')],
    );

void main() {
  test('mesaj an atant: ti revèy, pa tik', () {
    expect(
      tickState(pendingMessage(), otherOnline: true),
      TickState.pending,
    );
  });

  test('mesaj an atant sove epi rechaje nan kach la san doublon', () {
    final restored = ChatMessage.fromRow(pendingMessage().toRow());
    expect(restored.id, pendingMessage().id);
    expect(restored.pending, isTrue);
    expect(restored.body, 'Bonjou');
    expect(restored.reactions.single.emoji, '❤️');
  });

  test('rezime konvèsasyon sove epi rechaje', () {
    final summary = ConversationSummary(
      conversationId: 'conv-1',
      otherId: 'other',
      otherName: '+50900000000',
      otherPhone: '+50900000000',
      otherPhotoUrl: 'https://example.com/p.jpg',
      lastMessage: pendingMessage(),
      unreadCount: 2,
      lastMessageAt: DateTime(2026, 12, 16, 6, 46),
      pinned: true,
    );
    final restored = ConversationSummary.fromJson(summary.toJson());
    expect(restored.conversationId, 'conv-1');
    expect(restored.otherPhotoUrl, 'https://example.com/p.jpg');
    expect(restored.lastMessage?.pending, isTrue);
    expect(restored.unreadCount, 2);
    expect(restored.pinned, isTrue);
  });

  test('kach pèsistan: sove, li, lòt kont pa wè l, dekoneksyon efase l',
      () async {
    final dir = await Directory.systemTemp.createTemp('km_cache_test');
    addTearDown(() => dir.delete(recursive: true));
    OfflineCache.instance.overrideDirectory = dir;
    addTearDown(() => OfflineCache.instance.overrideDirectory = null);

    await OfflineCache.instance.save('user-1', {
      'owner': 'user-1',
      'pending': [pendingMessage().toRow()],
    });
    final loaded = await OfflineCache.instance.load('user-1');
    expect(loaded?['owner'], 'user-1');
    expect((loaded?['pending'] as List).length, 1);
    expect(await OfflineCache.instance.load('user-2'), isNull);

    await OfflineCache.instance.clear('user-1');
    expect(await OfflineCache.instance.load('user-1'), isNull);
  });

  test('dekoneksyon: ekriti an atant pa resisite mesaj yo apre strip/clear',
      () async {
    final dir = await Directory.systemTemp.createTemp('km_cache_strip');
    addTearDown(() => dir.delete(recursive: true));
    OfflineCache.instance.overrideDirectory = dir;
    addTearDown(() => OfflineCache.instance.overrideDirectory = null);

    await OfflineCache.instance.saveMerged('user-strip', {
      'messages': {
        'conv-1': [pendingMessage().toRow()],
      },
      'my_profile': {'display_name': 'Egzanp'},
    });
    // Ekriti an atant (pa tann) epi dekoneksyon touswit apre:
    // strip la pase apre ekriti a nan chèn lan, mesaj yo pa
    // reparèt sou disk la; sèlman pwofil + foto Akèy yo rete.
    final queued = OfflineCache.instance.saveMerged('user-strip', {
      'messages': {
        'conv-1': [pendingMessage().toRow()],
      },
    });
    await OfflineCache.instance.stripToHomePhotos('user-strip', [
      {'conversation_id': 'conv-1', 'other_id': 'other'},
    ]);
    await queued;
    final afterStrip = await OfflineCache.instance.load('user-strip');
    expect(afterStrip?['messages'], isNull);
    expect(afterStrip?['my_profile'], isNotNull);
    expect(afterStrip?['home_skeleton'], isNotNull);
    // Lòt kont lan pa wè anyen ladan l.
    expect(await OfflineCache.instance.load('user-lot'), isNull);

    final queued2 = OfflineCache.instance.saveMerged('user-strip', {
      'messages': {
        'conv-1': [pendingMessage().toRow()],
      },
    });
    await OfflineCache.instance.clear('user-strip');
    await queued2;
    expect(await OfflineCache.instance.load('user-strip'), isNull);
  });

  test('erè rezo sèlman mete mesaj an atant', () {
    expect(isNetworkError(const SocketException('Failed host lookup')), isTrue);
    expect(isNetworkError(Exception('ClientException: Connection closed')),
        isTrue);
    expect(isNetworkError(Exception('row-level security policy')), isFalse);
  });

  testWidgets('foto pwofil klikab louvri an gran plan', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: PersonAvatar(
              name: 'Aura',
              radius: 27,
              photoUrl: 'https://example.com/photo.jpg',
              openOnTap: true,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(PersonAvatar));
    await tester.pumpAndSettle();
    expect(find.byType(FullPhotoPage), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });
}
