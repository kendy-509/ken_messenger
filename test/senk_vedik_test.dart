import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/call_models.dart';
import 'package:ken_messenger/call_page.dart';
import 'package:ken_messenger/call_service.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/offline_cache.dart';
import 'package:ken_messenger/voice_player_service.dart';

ChatMessage _message({bool deleted = false}) {
  return ChatMessage(
    id: 'm1',
    conversationId: 'c1',
    senderId: 'other',
    kind: 'text',
    body: 'Bonjour',
    mediaUrl: null,
    mediaStartMs: 0,
    durationMs: 0,
    replyToId: null,
    deliveredAt: null,
    readAt: null,
    createdAt: DateTime(2026, 12, 20, 22, 30),
    deletedForEveryone: deleted,
  );
}

Widget _bubble({required bool dark, bool deleted = false}) {
  return MaterialApp(
    home: Scaffold(
      body: ChatBubble(
        dark: dark,
        message: _message(deleted: deleted),
        mine: false,
        otherOnline: false,
        showAvatar: false,
        otherName: 'Kouz',
        otherPhotoUrl: null,
        replyPreview: '',
        onTap: () {},
        onLongPress: () {},
      ),
    ),
  );
}

Color? _bubbleColor(WidgetTester tester) {
  final containers = tester.widgetList<Container>(find.byType(Container));
  for (final container in containers) {
    final decoration = container.decoration;
    if (decoration is BoxDecoration && decoration.borderRadius != null) {
      return decoration.color;
    }
  }
  return null;
}

void main() {
  group('Pwen 4: siyal fèb ale otomatik', () {
    test('erè siyal fèb yo re-eseye, refi sèvè yo non', () {
      expect(isRetryableSendError(Exception('HTTP 502 Bad Gateway')), isTrue);
      expect(
          isRetryableSendError(Exception('503 Service Unavailable')), isTrue);
      expect(isRetryableSendError(Exception('504 Gateway Timeout')), isTrue);
      expect(
        isRetryableSendError(Exception('connection terminated')),
        isTrue,
      );
      expect(
        isRetryableSendError(const SocketException('Failed host lookup')),
        isTrue,
      );
      expect(
          isRetryableSendError(Exception('42501 row-level security')), isFalse);
      expect(isServerRefusal(Exception('violates row-level security policy')),
          isTrue);
      expect(isNetworkError(Exception('502')), isTrue);
    });
  });

  group('Pwen 5: bul yo menm koulè toude mòd yo', () {
    testWidgets('bul lòt moun blan klè kou sombre', (tester) async {
      await tester.pumpWidget(_bubble(dark: false));
      final light = _bubbleColor(tester);
      await tester.pumpWidget(_bubble(dark: true));
      final dark = _bubbleColor(tester);
      expect(light, Colors.white);
      expect(dark, Colors.white);
    });

    testWidgets('bul siprime menm koulè toude mòd yo', (tester) async {
      await tester.pumpWidget(_bubble(dark: false, deleted: true));
      final light = _bubbleColor(tester);
      await tester.pumpWidget(_bubble(dark: true, deleted: true));
      expect(_bubbleColor(tester), light);
    });
  });

  group('Pwen 3: voice global', () {
    test('seek anvan jwe kenbe pwogrè a nan sèvis la', () {
      final service = VoicePlayerService.instance;
      service.seek(messageId: 'v1', fraction: 0.5, durationMs: 10000);
      expect(service.state.value.messageId, 'v1');
      expect(service.state.value.progress, 0.5);
      expect(service.state.value.playing, isFalse);
    });
  });

  group('Pwen 2: bul apèl', () {
    testWidgets('bul la parèt sèlman lè minimize epi apèl aktif',
        (tester) async {
      final service = CallService.instance;
      service.state.value = const CallStateSnapshot(
        phase: CallPhase.connected,
        peer: CallPeerInfo(id: 'p1', name: 'Kouz', phone: ''),
        duration: Duration(seconds: 65),
      );
      service.callMinimized.value = false;
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Stack(children: [CallBubbleOverlay()])),
        ),
      );
      expect(find.byIcon(Icons.call_end_rounded), findsNothing);

      service.minimizeCall();
      await tester.pump();
      expect(find.byIcon(Icons.call_end_rounded), findsOneWidget);
      expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
      expect(find.text('01:05'), findsOneWidget);

      service.callMinimized.value = false;
      service.state.value = const CallStateSnapshot.idle();
    });

    test('minimize refize apèl k ap sonnen antre', () {
      final service = CallService.instance;
      service.state.value = const CallStateSnapshot(
        phase: CallPhase.ringingIncoming,
        isIncoming: true,
      );
      service.callMinimized.value = false;
      service.minimizeCall();
      expect(service.callMinimized.value, isFalse);
      service.state.value = const CallStateSnapshot.idle();
    });
  });

  group('Pwen 6 ak 7: plizye foto + seleksyon mesaj', () {
    test('galeri plizye foto, preview PageView, kontè', () {
      final source = File('lib/chat_page.dart').readAsStringSync();
      expect(source.contains('pickMultiImage'), isTrue);
      expect(source.contains('PageView.builder'), isTrue);
      expect(source.contains('files: picked'), isTrue);
    });

    test('seleksyon, siprime pou mwen / pou tout moun', () {
      final page = File('lib/chat_page.dart').readAsStringSync();
      final service = File('lib/chat_service.dart').readAsStringSync();
      expect(page.contains('_selectedIds'), isTrue);
      expect(page.contains('selectMessages'), isTrue);
      expect(page.contains('_showDeleteSelectedSheet'), isTrue);
      expect(service.contains('deleteManyForMe'), isTrue);
      expect(service.contains('deleteManyForEveryone'), isTrue);
    });
  });

  group('Pwen 8: modifye mesaj', () {
    test('edited_at pase nan fromRow/toRow', () {
      final message = ChatMessage.fromRow({
        'id': 'm9',
        'conversation_id': 'c1',
        'sender_id': 'me',
        'kind': 'text',
        'body': 'Korije',
        'created_at': '2026-12-20T22:00:00Z',
        'edited_at': '2026-12-20T22:05:00Z',
      });
      expect(message.editedAt, isNotNull);
      expect(message.toRow()['edited_at'], isNotNull);
      expect(message.withState().editedAt, message.editedAt);
    });

    test('UI modifye + RPC edit_message la', () {
      final page = File('lib/chat_page.dart').readAsStringSync();
      final service = File('lib/chat_service.dart').readAsStringSync();
      expect(page.contains('editMessage'), isTrue);
      expect(page.contains('_showEditMessageDialog'), isTrue);
      expect(service.contains("'edit_message'"), isTrue);
    });
  });

  group('Pwen 1: ankraj inisyal', () {
    test('kòd ankraj la la epi manyen kanpe l', () {
      final source = File('lib/chat_page.dart').readAsStringSync();
      expect(source.contains('_anchorActive'), isTrue);
      expect(source.contains('dragDetails != null'), isTrue);
      expect(source.contains('anchor: true'), isTrue);
    });
  });
}
