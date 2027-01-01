import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/chat_service.dart';

ChatMessage pendingKind(String kind, Map<String, dynamic> body,
        {String? localMediaPath, String? mediaExtension}) =>
    ChatMessage(
      id: '11111111-1111-4111-8111-111111111111',
      conversationId: 'conv-1',
      senderId: 'mwen',
      kind: kind,
      body: jsonEncode({'v': 1, ...body}),
      mediaUrl: null,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: null,
      deliveredAt: null,
      readAt: null,
      createdAt: DateTime(2026, 12, 31, 20),
      pending: true,
      localMediaPath: localMediaPath,
      mediaExtension: mediaExtension,
    );

void main() {
  group('Gratter + Lèt san net: rete annatant, pa disparèt', () {
    test('scratch tèks pending siviv kach la (toRow/fromRow)', () {
      final m = pendingKind('scratch', {'text': 'sekrè'});
      final back = ChatMessage.fromRow(m.toRow());
      expect(back.kind, 'scratch');
      expect(back.pending, isTrue);
      expect(jsonDecode(back.body)['text'], 'sekrè');
      expect(tickState(back, otherOnline: false), TickState.pending);
    });

    test('scratch foto pending kenbe fichye lokal la', () {
      final m = pendingKind('scratch', {'text': 'gade'},
          localMediaPath: '/tmp/scratch.jpg', mediaExtension: 'jpg');
      final back = ChatMessage.fromRow(m.toRow());
      expect(back.kind, 'scratch');
      expect(back.pending, isTrue);
      expect(back.localMediaPath, '/tmp/scratch.jpg');
      expect(back.mediaExtension, 'jpg');
    });

    test('lèt pending siviv kach la', () {
      final m = pendingKind(
          'letter', {'text': 'bonjou', 'title': 'Pou ou', 'template': 'secret'});
      final back = ChatMessage.fromRow(m.toRow());
      expect(back.kind, 'letter');
      expect(back.pending, isTrue);
      expect(jsonDecode(back.body)['title'], 'Pou ou');
    });

    test('pwomès + lis pending kenbe done kat yo nan body a', () {
      final p = pendingKind('promise', {
        'promise_id': '22222222-2222-4222-8222-222222222222',
        'title': 'Pwomès',
        'detail': 'detay',
        'due_at': '2027-01-02T00:00:00.000Z',
      });
      final c = pendingKind('checklist', {
        'checklist_id': '33333333-3333-4333-8333-333333333333',
        'title': 'Lis',
        'items': [
          {
            'id': '44444444-4444-4444-8444-444444444444',
            'label': 'Pen',
            'position': 0
          }
        ],
      });
      for (final m in [p, c]) {
        final back = ChatMessage.fromRow(m.toRow());
        expect(back.pending, isTrue);
        expect(back.kind, m.kind);
      }
      expect(jsonDecode(c.body)['items'], hasLength(1));
    });

    test('limit kach la pa janm jete mesaj annatant yo', () {
      final sent = [
        for (var i = 0; i < 200; i++)
          ChatMessage(
            id: 'sent-$i',
            conversationId: 'conv-1',
            senderId: 'zanmi',
            kind: 'text',
            body: 'm$i',
            mediaUrl: null,
            mediaStartMs: 0,
            durationMs: 0,
            replyToId: null,
            deliveredAt: DateTime(2026, 12, 31, 19),
            readAt: null,
            createdAt: DateTime(2026, 12, 31, 19).add(Duration(minutes: i)),
          ),
      ];
      final scratch = pendingKind('scratch', {'text': 'sekrè'});
      final letter = pendingKind('letter', {'text': 'lèt'});
      final kept = limitCachedMessages([...sent, scratch, letter]);
      expect(kept.where((m) => m.pending), hasLength(2));
      expect(kept.any((m) => m.kind == 'scratch'), isTrue);
      expect(kept.any((m) => m.kind == 'letter'), isTrue);
    });

    test('sous la: _sendKind pase nan file pending la, pa insert dirèk', () {
      final ken = File('lib/ken_features.dart').readAsStringSync();
      expect(ken.contains('sendKindMessage'), isTrue);
      expect(ken.contains("from('messages').insert"), isFalse);
      final chat = File('lib/chat_service.dart').readAsStringSync();
      // Menm file ak tèks la + flush otomatik.
      expect(chat.contains('Future<void> sendKindMessage'), isTrue);
      expect(chat.contains('_ensureKindCompanionRows'), isTrue);
      // Refresh stale pa efase mesaj ki rive pandan l ap kouri.
      expect(chat.contains('knownSince'), isTrue);
      expect(chat.contains('refreshStartedAt'), isTrue);
    });
  });
}
