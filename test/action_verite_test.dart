import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/action_verite_logic.dart';
import 'package:ken_messenger/action_verite_service.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/game_service.dart';

void main() {
  group('Wou Action ou Vérité: repatisyon 3:1', () {
    test('8 segman egal, lòd V V V A V V V A', () {
      expect(ActionVeriteLogic.segmentCount, 8);
      expect(ActionVeriteLogic.segments,
          [false, false, false, true, false, false, false, true]);
      expect(ActionVeriteLogic.veriteCount, 6);
      expect(ActionVeriteLogic.actionCount, 2);
      // 3 Vérité pou 1 Action.
      expect(ActionVeriteLogic.veriteCount, ActionVeriteLogic.actionCount * 3);
      expect(ActionVeriteLogic.isActionSegment(3), isTrue);
      expect(ActionVeriteLogic.isActionSegment(7), isTrue);
      expect(ActionVeriteLogic.isActionSegment(0), isFalse);
      expect(ActionVeriteLogic.isActionSegment(8), isFalse);
      expect(ActionVeriteLogic.isActionSegment(-1), isFalse);
    });

    test('pa 2 Action kole: apre Action, segman Action yo retire', () {
      final allowed = ActionVeriteLogic.allowedSegments(lastWasAction: true);
      expect(allowed, [0, 1, 2, 4, 5, 6]);
      expect(allowed.any(ActionVeriteLogic.isActionSegment), isFalse);
      final all = ActionVeriteLogic.allowedSegments(lastWasAction: false);
      expect(all, [0, 1, 2, 3, 4, 5, 6, 7]);
    });

    test('simulation tiraj: Action pa janm tonbe 2 fwa kole', () {
      final rand = math.Random(42);
      var lastWasAction = false;
      var actions = 0;
      for (var i = 0; i < 2000; i++) {
        final allowed =
            ActionVeriteLogic.allowedSegments(lastWasAction: lastWasAction);
        final seg = allowed[rand.nextInt(allowed.length)];
        final isAction = ActionVeriteLogic.isActionSegment(seg);
        expect(isAction && lastWasAction, isFalse,
            reason: '2 Action kole nan tiraj $i');
        if (isAction) actions++;
        lastWasAction = isAction;
      }
      // Action rete posib, men pi ra pase 1/4 (règ anti-kole a).
      expect(actions, greaterThan(0));
      expect(actions / 2000, lessThan(0.25));
    });
  });

  group('Wou a: ang ak flèch anlè a', () {
    test('chak segman 45 degre, sant yo regilye', () {
      expect(ActionVeriteLogic.segmentSweep, closeTo(math.pi / 4, 1e-12));
      expect(
          ActionVeriteLogic.segmentCenterAngle(0), closeTo(math.pi / 8, 1e-12));
      expect(ActionVeriteLogic.segmentCenterAngle(7),
          closeTo(15 * math.pi / 8, 1e-12));
    });

    test('targetRotation: flèch la tonbe sou segman sib la', () {
      for (var seg = 0; seg < 8; seg++) {
        final target = ActionVeriteLogic.targetRotation(
            currentRotation: 1.3, segment: seg);
        expect(ActionVeriteLogic.segmentUnderArrow(target), seg,
            reason: 'segman $seg');
        // Toujou pi devan: omwen 4 tou konplè anplis.
        expect(target, greaterThan(1.3 + 4 * 2 * math.pi - 0.001));
      }
    });

    test('segmentUnderArrow san wotasyon = segman 0', () {
      expect(ActionVeriteLogic.segmentUnderArrow(0), 0);
    });
  });

  group('Limit videyo Action an', () {
    test('5500 ms maksimòm, kliyan ak sèvè menm limit', () {
      expect(ActionVeriteLogic.maxVideoMs, 5500);
      expect(ActionVeriteLogic.videoDurationAllowed(5000), isTrue);
      expect(ActionVeriteLogic.videoDurationAllowed(5500), isTrue);
      expect(ActionVeriteLogic.videoDurationAllowed(5501), isFalse);
      expect(ActionVeriteLogic.videoDurationAllowed(0), isFalse);
    });
  });

  group('Eta maske + kesyon yo', () {
    test('vi maske a pa gen media_url, pending media san URL', () {
      final st = ActionVeriteState.fromJson({
        'phase': 'await_view',
        'my_turn': false,
        'segment': 3,
        'spin_seq': 5,
        'prompt_text': 'Defi mwen an',
        'last_was_action': true,
        'round': 2,
        'pending_media': {
          'id': 'm1',
          'kind': 'video',
          'mine': false,
          'duration_ms': 4200,
          'opened': false,
          'viewed': false,
        },
      });
      expect(st.isAction, isTrue);
      expect(st.pendingMedia?.kind, 'video');
      expect(st.pendingMedia?.mine, isFalse);
      expect(st.pendingMedia?.durationMs, 4200);
    });

    test('lide lokal yo: Vérité + Action, fransè + kreyòl', () {
      for (final action in [false, true]) {
        for (final lang in ['fr', 'ht']) {
          final idea = ActionVeriteIdeas.randomIdea(action: action, lang: lang);
          expect(idea, isNotEmpty);
          expect(idea.length, lessThanOrEqualTo(250));
        }
      }
    });

    test('faz prompt: Jwè B ekri kesyon/defi a (250 max)', () {
      final st = ActionVeriteState.fromJson({
        'phase': 'prompt',
        'my_turn': true,
        'segment': 0,
        'spin_seq': 3,
        'prompt_text': null,
      });
      expect(st.phase, 'prompt');
      expect(st.myTurn, isTrue);
      expect(st.isAction, isFalse);
      expect(st.promptText, isNull);
    });

    test('sesyon action_verite rekonèt + non an', () {
      final s = GameSession.fromRow({
        'id': 's1',
        'conversation_id': 'c1',
        'game': 'action_verite',
        'status': 'active',
        'inviter_id': 'a',
        'invitee_id': 'b',
        'x_player_id': 'a',
        'o_player_id': 'b',
      });
      expect(s.isActionVerite, isTrue);
      expect(s.gameName, 'Action ou Vérité');
    });

    test('kle tradiksyon yo egziste nan 4 lang yo', () {
      const keys = [
        'gameActionVerite',
        'avSubtitle',
        'avVerite',
        'avAction',
        'avSpin',
        'avPass',
        'avOneView',
        'avVideoTooLong',
        'avWriteQuestion',
        'avWriteChallenge',
        'avIdea',
      ];
      for (final lang in ['fr', 'ht', 'en', 'es']) {
        AppSettings.instance.language.value = lang;
        for (final key in keys) {
          expect(AppSettings.instance.t(key), isNot(key), reason: '$lang/$key');
        }
      }
      AppSettings.instance.language.value = 'fr';
    });
  });
}
