import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/balon_service.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/config.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:ken_messenger/push_service.dart';
import 'package:ken_messenger/status_service.dart';

ChatMessage msg({
  String id = 'm1',
  bool pending = false,
  bool failed = false,
  DateTime? deliveredAt,
  DateTime? readAt,
  DateTime? createdAt,
}) {
  return ChatMessage(
    id: id,
    conversationId: 'c1',
    senderId: 'me',
    kind: 'text',
    body: 'Bonjou',
    mediaUrl: null,
    mediaStartMs: 0,
    durationMs: 0,
    replyToId: null,
    deliveredAt: deliveredAt,
    readAt: readAt,
    createdAt: createdAt ?? DateTime(2026, 12, 17, 12),
    pending: pending,
    failed: failed,
  );
}

void main() {
  group('C1 tik onèt', () {
    test('online pa bay delivered: sèlman delivered_at sèvè a', () {
      expect(tickState(msg(), otherOnline: true), TickState.sent);
      expect(
        tickState(msg(deliveredAt: DateTime.now())),
        TickState.delivered,
      );
      expect(
        tickState(
          msg(deliveredAt: DateTime.now(), readAt: DateTime.now()),
        ),
        TickState.read,
      );
    });

    test('pending ak failed gen pwòp eta yo', () {
      expect(tickState(msg(pending: true)), TickState.pending);
      expect(tickState(msg(failed: true)), TickState.failed);
    });
  });

  group('C16 lòd mesaj', () {
    test('pending/failed toujou apre mesaj sèvè yo', () {
      final server = msg(
        id: 's1',
        createdAt: DateTime(2026, 12, 17, 13),
      );
      final pending = msg(
        id: 'p1',
        pending: true,
        createdAt: DateTime(2026, 12, 17, 11),
      );
      final failed = msg(
        id: 'f1',
        failed: true,
        createdAt: DateTime(2026, 12, 17, 10),
      );
      final sorted = [pending, failed, server]..sort(compareChatMessages);
      expect(sorted.first.id, 's1');
      expect(sorted.map((m) => m.id).toSet(), {'s1', 'p1', 'f1'});
    });
  });

  group('C19 isUuid', () {
    test('uuid valab sèlman', () {
      expect(isUuid('123e4567-e89b-12d3-a456-426614174000'), isTrue);
      expect(isUuid('null'), isFalse);
      expect(isUuid(''), isFalse);
      expect(isUuid(null), isFalse);
      expect(isUuid('abc'), isFalse);
    });
  });

  group('C26 normalizePhone', () {
    test('vid rete vid, + rete, 8 chif vin +509', () {
      expect(KmConfig.normalizePhone(''), '');
      expect(KmConfig.normalizePhone('  '), '');
      expect(KmConfig.normalizePhone('+50937123456'), '+50937123456');
      expect(KmConfig.normalizePhone('37123456'), '+50937123456');
      expect(KmConfig.normalizePhone('+1 305 555 0100'), '+13055550100');
    });
  });

  group('C8 rezime sèvè', () {
    test('unreadByConversation sèvè a gen priyorite', () {
      final summaries = buildSummaries(
        conversationRows: [
          {
            'id': 'c1',
            'user_low': 'me',
            'user_high': 'alice',
            'last_message_at': '2026-12-17T12:00:00Z',
          },
        ],
        messageRows: [
          {
            'id': 'm1',
            'conversation_id': 'c1',
            'sender_id': 'alice',
            'kind': 'text',
            'body': 'Bonjou',
            'created_at': '2026-12-17T12:00:00Z',
            'read_at': null,
          },
        ],
        deletedForMeIds: const {},
        profilesById: const {},
        myId: 'me',
        unreadByConversation: const {'c1': 7},
      );
      expect(summaries.single.unreadCount, 7);
    });
  });

  group('C10 pil diskisyon louvri', () {
    test('A, B anlè, retounen A: A rete aktif', () {
      PushService.pushActiveConversation('a');
      PushService.pushActiveConversation('b');
      expect(PushService.activeConversationId, 'b');
      PushService.removeActiveConversation('b');
      expect(PushService.activeConversationId, 'a');
      PushService.removeActiveConversation('a');
      expect(PushService.activeConversationId, isNull);
    });
  });

  group('C32/C35 sesyon jwèt', () {
    Map<String, dynamic> row({
      String status = 'invited',
      String board = '.........',
      DateTime? createdAt,
      DateTime? updatedAt,
    }) {
      return {
        'id': 's1',
        'conversation_id': 'c1',
        'status': status,
        'inviter_id': 'a',
        'invitee_id': 'b',
        'x_player_id': 'a',
        'o_player_id': 'b',
        'turn_id': null,
        'board': board,
        'winner_id': null,
        'winning_line': null,
        'rematch_requested_by': null,
        'round': 1,
        'score_x': 0,
        'score_o': 0,
        'draws': 0,
        'created_at': createdAt?.toUtc().toIso8601String(),
        'updated_at': updatedAt?.toUtc().toIso8601String(),
      };
    }

    test('envitasyon 24h ekspire, nouvo a non', () {
      final old = GameSession.fromRow(
        row(createdAt: DateTime.now().subtract(const Duration(hours: 25))),
      );
      expect(old.isStaleInvite, isTrue);
      final fresh = GameSession.fromRow(row(createdAt: DateTime.now()));
      expect(fresh.isStaleInvite, isFalse);
    });

    test('tablo kase netwaye an 9 kaz X/O/.', () {
      expect(GameSession.fromRow(row(board: 'XX')).board, '.........');
      expect(GameSession.fromRow(row(board: 'X?O......')).board, 'X.O......');
      expect(GameSession.fromRow(row(board: 'XXXOO....')).board, 'XXXOO....');
    });
  });

  group('C31 offset sèvè Balon', () {
    test('serverNow aplike offset la', () {
      final st = BalonState.fromRow({
        'seed': 1,
        'starts_at': '2026-12-17T12:00:00Z',
        'ends_at': '2026-12-17T12:01:00Z',
        'pops_x': 0,
        'pops_o': 0,
        'points_x': 0,
        'points_o': 0,
        'popped_x': <int>[],
        'popped_o': <int>[],
      }).withOffset(60000);
      final diff = st.serverNow().difference(DateTime.now()).inSeconds;
      expect(diff, inInclusiveRange(58, 62));
    });
  });

  group('C47 pwofil an dirèk nan statut', () {
    test('foto/non ajou gen priyorite sou snapshot la', () {
      final now = DateTime(2026, 12, 17, 14);
      final item = StatusItem(
        id: '1',
        ownerId: 'me',
        ownerName: 'Ansyen Non',
        ownerPhone: '+50937000000',
        ownerPhotoUrl: 'https://example.com/old.jpg',
        kind: 'text',
        textContent: 'x',
        textColor: 0xFF111114,
        bgIndex: 0,
        mediaUrl: null,
        mediaStartMs: 0,
        durationMs: 5000,
        createdAt: now,
        expiresAt: now.add(const Duration(hours: 24)),
      );
      final groups = groupStatuses(
        [item],
        const {},
        'me',
        now: now,
        profilesById: const {
          'me': {
            'display_name': 'Nouvo Non',
            'phone': '+50937111111',
            'photo_url': 'https://example.com/new.jpg',
          },
        },
      );
      expect(groups.single.ownerName, 'Nouvo Non');
      expect(groups.single.ownerPhotoUrl, 'https://example.com/new.jpg');
    });
  });

  group('Tradiksyon vag C', () {
    test('nouvo kle yo nan 4 lang yo', () {
      const keys = [
        'messageFailed',
        'retrySend',
        'loadOlder',
        'accountBanned',
        'accountBannedText',
        'pendingLogoutWarning',
        'ownNumber',
      ];
      for (final lang in ['fr', 'ht', 'en', 'es']) {
        AppSettings.instance.language.value = lang;
        for (final key in keys) {
          expect(AppSettings.instance.t(key), isNot(key),
              reason: '$lang $key');
        }
      }
      AppSettings.instance.language.value = 'fr';
    });
  });
}
