import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/chat_service.dart';

ChatMessage message({
  String id = 'm1',
  String senderId = 'me',
  String kind = 'text',
  String body = 'Bonjou',
  DateTime? deliveredAt,
  DateTime? readAt,
  DateTime? createdAt,
  String? statusId,
  String? statusKind,
  String? statusText,
}) {
  return ChatMessage(
    id: id,
    conversationId: 'c1',
    senderId: senderId,
    kind: kind,
    body: body,
    mediaUrl: null,
    mediaStartMs: 0,
    durationMs: 0,
    replyToId: null,
    statusId: statusId,
    statusKind: statusKind,
    statusText: statusText,
    deliveredAt: deliveredAt,
    readAt: readAt,
    createdAt: createdAt ?? DateTime(2026, 12, 15, 18, 41),
  );
}

void main() {
  group('Tik onèt yo', () {
    test('✓ lè lòt moun lan pa online epi poko resevwa', () {
      expect(tickState(message(), otherOnline: false), TickState.sent);
    });

    test('✓ sèlman lè li online men sèvè a poko di delivered (C1)', () {
      expect(tickState(message(), otherOnline: true), TickState.sent);
    });

    test('✓✓ lè telefòn li resevwa l', () {
      expect(
        tickState(message(deliveredAt: DateTime.now()), otherOnline: false),
        TickState.delivered,
      );
    });

    test('✓✓ ble lè li li l', () {
      expect(
        tickState(
          message(deliveredAt: DateTime.now(), readAt: DateTime.now()),
          otherOnline: false,
        ),
        TickState.read,
      );
    });
  });

  group('Rezime diskisyon Akèy la', () {
    test('pi resan an premye, badj non-li, efase pou mwen retire', () {
      final summaries = buildSummaries(
        conversationRows: [
          {
            'id': 'c1',
            'user_low': 'me',
            'user_high': 'widline',
            'last_message_at': '2026-12-15T18:00:00Z',
          },
          {
            'id': 'c2',
            'user_low': 'patricia',
            'user_high': 'me',
            'last_message_at': '2026-12-15T19:00:00Z',
          },
        ],
        messageRows: [
          {
            'id': 'm1',
            'conversation_id': 'c1',
            'sender_id': 'widline',
            'kind': 'text',
            'body': 'Bonjou Kendy',
            'created_at': '2026-12-15T18:00:00Z',
            'read_at': null,
          },
          {
            'id': 'm2',
            'conversation_id': 'c1',
            'sender_id': 'widline',
            'kind': 'text',
            'body': 'Ou wè statut mwen an ?',
            'created_at': '2026-12-15T18:05:00Z',
            'read_at': null,
          },
          {
            'id': 'm3',
            'conversation_id': 'c2',
            'sender_id': 'me',
            'kind': 'text',
            'body': 'Oke',
            'created_at': '2026-12-15T19:00:00Z',
            'read_at': null,
          },
        ],
        deletedForMeIds: {'m2'},
        profilesById: {
          'widline': {
            'display_name': 'Widline Pierre',
            'phone': '+50934125678',
            'photo_url': null,
          },
          'patricia': {
            'display_name': 'Patricia',
            'phone': '+50937000000',
            'photo_url': null,
          },
        },
        myId: 'me',
      );
      expect(summaries.length, 2);
      expect(summaries.first.otherName, 'Patricia');
      expect(summaries.last.otherName, 'Widline Pierre');
      expect(summaries.last.lastMessage?.body, 'Bonjou Kendy');
      expect(summaries.last.unreadCount, 1);
    });
  });

  group('Achiv / epingle / efase diskisyon', () {
    List<ConversationSummary> build(
      Map<String, Map<String, dynamic>> settings,
    ) {
      return buildSummaries(
        conversationRows: [
          {
            'id': 'c1',
            'user_low': 'me',
            'user_high': 'widline',
            'last_message_at': '2026-12-15T18:00:00Z',
          },
          {
            'id': 'c2',
            'user_low': 'patricia',
            'user_high': 'me',
            'last_message_at': '2026-12-15T19:00:00Z',
          },
        ],
        messageRows: [
          {
            'id': 'm1',
            'conversation_id': 'c1',
            'sender_id': 'widline',
            'kind': 'text',
            'body': 'Bonjou',
            'created_at': '2026-12-15T18:00:00Z',
            'read_at': null,
          },
          {
            'id': 'm2',
            'conversation_id': 'c2',
            'sender_id': 'patricia',
            'kind': 'text',
            'body': 'Oke',
            'created_at': '2026-12-15T19:00:00Z',
            'read_at': null,
          },
        ],
        deletedForMeIds: const {},
        profilesById: {
          'widline': {'display_name': 'Widline', 'phone': '+5091'},
          'patricia': {'display_name': 'Patricia', 'phone': '+5092'},
        },
        myId: 'me',
        settingsByConversation: settings,
      );
    }

    test('epingle a monte anlè menm si lòt la pi resan', () {
      final s = build({
        'c1': {'pinned': true},
      });
      expect(s.first.otherName, 'Widline');
      expect(s.first.pinned, isTrue);
    });

    test('achive a make achive', () {
      final s = build({
        'c2': {'archived': true},
      });
      expect(s.firstWhere((x) => x.otherName == 'Patricia').archived, isTrue);
      expect(s.firstWhere((x) => x.otherName == 'Widline').archived, isFalse);
    });

    test('efase a kache, nouvo mesaj apre efasman fè l reparèt', () {
      final hidden = build({
        'c1': {'deleted_at': '2026-12-15T18:30:00Z'},
      });
      expect(
        hidden.firstWhere((x) => x.otherName == 'Widline').deleted,
        isTrue,
      );
      final back = build({
        'c2': {'deleted_at': '2026-12-15T18:30:00Z'},
      });
      expect(
        back.firstWhere((x) => x.otherName == 'Patricia').deleted,
        isFalse,
      );
    });
  });

  test('Fond d\'écran: preset yo + foto URL', () {
    expect(wallpaperPresets.length, greaterThanOrEqualTo(6));
    expect(wallpaperDecoration('preset:blue', false).gradient, isNotNull);
    // Foto URL la pase pa CachedNetImage (kach disk) nan paj la,
    // pa NetworkImage nan decoration an ankò.
    expect(
      wallpaperDecoration('https://example.com/bg.jpg', false).image,
      isNull,
    );
    expect(wallpaperDecoration('default', true).gradient, isNotNull);
    // Fond pa defo a rete blan; 5 foto yo se chwa anplis.
    expect(wallpaperPresets.first.key, 'default');
    expect(wallpaperPresets.first.asset, isNull);
    final photos = wallpaperPresets.where((p) => p.asset != null).toList();
    expect(photos.length, 5);
    for (final photo in photos) {
      expect(
        wallpaperDecoration('preset:${photo.key}', false).image,
        isNotNull,
      );
    }
  });

  test('Fond foto: sèlman fichye pa m ki ka efase', () {
    const uid = 'user-1';
    expect(
      ChatService.ownChatMediaPath(
        'https://x.supabase.co/storage/v1/object/public/chat-media/user-1/abc.jpg',
        uid,
      ),
      'user-1/abc.jpg',
    );
    // Preset/defò: okenn fichye pou efase.
    expect(ChatService.ownChatMediaPath('preset:blue', uid), isNull);
    expect(ChatService.ownChatMediaPath('default', uid), isNull);
    expect(ChatService.ownChatMediaPath(null, uid), isNull);
    // Fichye yon lòt moun: pa janm efase l.
    expect(
      ChatService.ownChatMediaPath(
        'https://x.supabase.co/storage/v1/object/public/chat-media/user-2/abc.jpg',
        uid,
      ),
      isNull,
    );
  });

  testWidgets('Bul nwa pou mwen, bul blan pou lòt moun lan', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ChatBubble(
                dark: false,
                message: message(body: 'Bonsoir baz'),
                mine: true,
                otherOnline: true,
                showAvatar: false,
                otherName: 'Widline Pierre',
                otherPhotoUrl: null,
                replyPreview: '',
                onTap: () {},
                onLongPress: () {},
              ),
              ChatBubble(
                dark: false,
                message: message(
                  id: 'm2',
                  senderId: 'widline',
                  body: 'Bonjou Kendy',
                ),
                mine: false,
                otherOnline: true,
                showAvatar: true,
                otherName: 'Widline Pierre',
                otherPhotoUrl: null,
                replyPreview: '',
                onTap: () {},
                onLongPress: () {},
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Bonsoir baz'), findsOneWidget);
    expect(find.text('Bonjou Kendy'), findsOneWidget);
    expect(find.text('18:41'), findsNWidgets(2));
    // Tik ✓ sèlman: online pa vle di delivered (C1, tik onèt).
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  test('Repons statut: aperçu a soti nan liy sèvè a', () {
    final m = ChatMessage.fromRow({
      'id': 'm9',
      'conversation_id': 'c1',
      'sender_id': 'widline',
      'kind': 'text',
      'body': 'hmm',
      'status_id': 's1',
      'status_kind': 'photo',
      'status_text': 'Bon bagay',
      'status_media_url': 'https://example.com/s.jpg',
      'status_owner_id': 'me',
      'created_at': '2026-12-16T11:31:00Z',
    });
    expect(m.isStatusReply, isTrue);
    expect(m.statusKind, 'photo');
    expect(m.statusText, 'Bon bagay');
    expect(message().isStatusReply, isFalse);
  });

  testWidgets('Chan repons statut: pwòp statut mwen = Vous', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ChatBubble(
                dark: false,
                message: message(
                  id: 'm3',
                  senderId: 'aura',
                  body: 'hmm',
                  statusId: 's1',
                  statusKind: 'text',
                  statusText: 'Trading',
                ),
                mine: false,
                otherOnline: true,
                showAvatar: true,
                otherName: 'Aura',
                otherPhotoUrl: null,
                replyPreview: '',
                onTap: () {},
                onLongPress: () {},
              ),
              ChatBubble(
                dark: false,
                message: message(
                  id: 'm4',
                  body: 'Bèl statut',
                  statusId: 's2',
                  statusKind: 'voice',
                ),
                mine: true,
                otherOnline: true,
                showAvatar: false,
                otherName: 'Aura',
                otherPhotoUrl: null,
                replyPreview: '',
                onTap: () {},
                onLongPress: () {},
              ),
            ],
          ),
        ),
      ),
    );
    // Yo reponn pwòp statut mwen: « Vous », pa non mwen.
    expect(find.text('Vous'), findsOneWidget);
    expect(find.text('Réponse à votre statut'), findsOneWidget);
    // Mwen reponn statut lòt moun lan: non li parèt.
    expect(find.text('Aura'), findsOneWidget);
    expect(find.text('Réponse à son statut'), findsOneWidget);
    expect(find.text('Trading'), findsOneWidget);
    expect(find.text('hmm'), findsOneWidget);
  });
}
