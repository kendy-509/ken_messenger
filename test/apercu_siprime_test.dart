import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/shell_page.dart';

ChatMessage msg(
  String id,
  String sender,
  DateTime at, {
  String body = 'sekre',
  bool deleted = false,
  DateTime? readAt,
}) {
  return ChatMessage(
    id: id,
    conversationId: 'a',
    senderId: sender,
    kind: 'photo',
    body: body,
    mediaUrl: 'https://x/chat-media/me/$id.jpg',
    mediaStartMs: 0,
    durationMs: 0,
    replyToId: 'r1',
    statusText: 'statut sekre',
    deliveredAt: null,
    readAt: readAt,
    createdAt: at,
    deletedForEveryone: deleted,
    reactions: const [(userId: 'me', emoji: '❤️')],
  );
}

ConversationSummary summary(ChatMessage? last, {int unread = 0}) {
  return ConversationSummary(
    conversationId: 'a',
    otherId: 'other',
    otherName: '+5090000',
    otherPhone: '+5090000',
    otherPhotoUrl: null,
    lastMessage: last,
    unreadCount: unread,
    lastMessageAt: last?.createdAt ?? DateTime(2026),
  );
}

void main() {
  final t0 = DateTime(2026, 12, 19, 9);

  group('tras mesaj siprime pou tout moun', () {
    test('tombstone retire tout kontni, medya, repons, reyaksyon', () {
      final tomb = msg('1', 'me', t0).tombstone();
      expect(tomb.deletedForEveryone, isTrue);
      expect(tomb.body, isEmpty);
      expect(tomb.mediaUrl, isNull);
      expect(tomb.replyToId, isNull);
      expect(tomb.statusText, isNull);
      expect(tomb.reactions, isEmpty);
      final row = tomb.toRow();
      expect(row['body'], isEmpty);
      expect(row['media_url'], isNull);
      expect(row['_deleted_everyone'], isTrue);
      expect(row.toString().contains('sekre'), isFalse);
    });

    test('fromRow sèvè ak deleted_for_everyone_at pa janm pote kontni', () {
      final m = ChatMessage.fromRow({
        'id': '1',
        'conversation_id': 'a',
        'sender_id': 'other',
        'kind': 'photo',
        'body': 'sekre',
        'media_url': 'https://x/chat-media/other/1.jpg',
        'reply_to': 'r1',
        'status_text': 'sekre',
        'created_at': t0.toUtc().toIso8601String(),
        'deleted_for_everyone_at': t0.toUtc().toIso8601String(),
        '_reactions': [
          ['me', '❤️']
        ],
      });
      expect(m.deletedForEveryone, isTrue);
      expect(m.body, isEmpty);
      expect(m.mediaUrl, isNull);
      expect(m.reactions, isEmpty);
    });

    test('aperçu lis la: eta siprime a nan 4 lang yo, san kontni', () {
      final s = summary(msg('1', 'other', t0).tombstone());
      final expected = {
        'fr': 'Ce message a été supprimé',
        'ht': 'Mesaj sa a efase',
        'en': 'This message was deleted',
        'es': 'Este mensaje fue eliminado',
      };
      for (final entry in expected.entries) {
        AppSettings.instance.language.value = entry.key;
        expect(chatPreview(s), entry.value);
        expect(chatPreview(s).contains('sekre'), isFalse);
      }
      AppSettings.instance.language.value = 'fr';
    });

    test('realtime: tras la ranplase aperçu a, badj non-li a desann', () {
      final list = [summary(msg('1', 'other', t0), unread: 1)];
      final next = applyMessageToSummaries(
        list,
        msg('1', 'other', t0).tombstone(),
        'me',
      )!;
      expect(next.first.lastMessage!.deletedForEveryone, isTrue);
      expect(next.first.lastMessage!.body, isEmpty);
      expect(next.first.unreadCount, 0);
    });

    test('buildSummaries: tras la se dènye mesaj la, pa konte non-li', () {
      final summaries = buildSummaries(
        conversationRows: [
          {
            'id': 'a',
            'user_low': 'me',
            'user_high': 'other',
            'last_message_at': t0.toUtc().toIso8601String(),
          }
        ],
        messageRows: [
          msg('0', 'other', t0.subtract(const Duration(minutes: 5)),
                  body: 'ansyen')
              .toRow(),
          {
            ...msg('1', 'other', t0).toRow(),
            'deleted_for_everyone_at': t0.toUtc().toIso8601String(),
          },
        ],
        deletedForMeIds: const {},
        profilesById: const {
          'other': {'phone': '+5090000', 'photo_url': null}
        },
        myId: 'me',
      );
      expect(summaries.first.lastMessage!.id, '1');
      expect(summaries.first.lastMessage!.deletedForEveryone, isTrue);
      expect(summaries.first.unreadCount, 1); // sèlman mesaj 0 a
    });

    test('efase pou mwen: aperçu a pase sou mesaj anvan an', () {
      final summaries = buildSummaries(
        conversationRows: [
          {
            'id': 'a',
            'user_low': 'me',
            'user_high': 'other',
            'last_message_at': t0.toUtc().toIso8601String(),
          }
        ],
        messageRows: [
          msg('0', 'other', t0.subtract(const Duration(minutes: 5)),
                  body: 'ansyen')
              .toRow(),
          msg('1', 'me', t0).toRow(),
        ],
        deletedForMeIds: const {'1'},
        profilesById: const {
          'other': {'phone': '+5090000', 'photo_url': null}
        },
        myId: 'me',
      );
      expect(summaries.first.lastMessage!.id, '0');
      expect(summaries.first.lastMessage!.body, 'ansyen');
    });
  });

  group('diferansyasyon lis la (san refresh vizib)', () {
    test('menm lis la: egal, pa ranplase', () {
      final a = [summary(msg('1', 'other', t0), unread: 1)];
      final b = [summary(msg('1', 'other', t0), unread: 1)];
      expect(summariesVisiblyEqual(a, b), isTrue);
    });

    test('aperçu ki chanje an tras: pa egal, lis la mete ajou', () {
      final a = [summary(msg('1', 'other', t0))];
      final b = [summary(msg('1', 'other', t0).tombstone())];
      expect(summariesVisiblyEqual(a, b), isFalse);
    });

    test('badj oswa lòd ki chanje: pa egal', () {
      final a = [summary(msg('1', 'other', t0), unread: 1)];
      final b = [summary(msg('1', 'other', t0), unread: 0)];
      expect(summariesVisiblyEqual(a, b), isFalse);
      expect(summariesVisiblyEqual(a, const []), isFalse);
    });
  });
}
