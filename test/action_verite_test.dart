import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/action_verite_logic.dart';
import 'package:ken_messenger/action_verite_service.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/game_service.dart';

void main() {
  group('Wou Action ou Vérité: 5 Vérité / 3 Action gaye', () {
    test('8 segman egal, Action=[1,4,6] Vérité=[0,2,3,5,7]', () {
      expect(ActionVeriteLogic.segmentCount, 8);
      expect(ActionVeriteLogic.segments,
          [false, true, false, false, true, false, true, false]);
      expect(ActionVeriteLogic.actionSegments, [1, 4, 6]);
      expect(ActionVeriteLogic.veriteSegments, [0, 2, 3, 5, 7]);
      expect(ActionVeriteLogic.veriteCount, 5);
      expect(ActionVeriteLogic.actionCount, 3);
      // Pa janm 2 Action kole alantou sèk la (7 -> 0 tou).
      for (var i = 0; i < 8; i++) {
        expect(
            ActionVeriteLogic.isActionSegment(i) &&
                ActionVeriteLogic.isActionSegment((i + 1) % 8),
            isFalse);
      }
      expect(ActionVeriteLogic.isActionSegment(1), isTrue);
      expect(ActionVeriteLogic.isActionSegment(4), isTrue);
      expect(ActionVeriteLogic.isActionSegment(6), isTrue);
      expect(ActionVeriteLogic.isActionSegment(3), isFalse);
      expect(ActionVeriteLogic.isActionSegment(7), isFalse);
      expect(ActionVeriteLogic.isActionSegment(0), isFalse);
      expect(ActionVeriteLogic.isActionSegment(8), isFalse);
      expect(ActionVeriteLogic.isActionSegment(-1), isFalse);
    });

    test('balans: apre Action Vérité sèlman, apre 3 Vérité Action sèlman',
        () {
      expect(ActionVeriteLogic.allowedSegments(lastWasAction: true),
          [0, 2, 3, 5, 7]);
      expect(
          ActionVeriteLogic.allowedSegments(
              lastWasAction: false, veriteStreak: 3),
          [1, 4, 6]);
      expect(
          ActionVeriteLogic.allowedSegments(
              lastWasAction: false, veriteStreak: 2),
          [0, 1, 2, 3, 4, 5, 6, 7]);
    });

    test('simulation tiraj: Action pa janm tonbe 2 fwa kole', () {
      final rand = math.Random(42);
      var lastWasAction = false;
      var veriteStreak = 0;
      var actions = 0;
      for (var i = 0; i < 2000; i++) {
        final allowed = ActionVeriteLogic.allowedSegments(
            lastWasAction: lastWasAction, veriteStreak: veriteStreak);
        final seg = allowed[rand.nextInt(allowed.length)];
        final isAction = ActionVeriteLogic.isActionSegment(seg);
        expect(isAction && lastWasAction, isFalse,
            reason: '2 Action kole nan tiraj $i');
        expect(veriteStreak, lessThanOrEqualTo(3));
        if (isAction) {
          actions++;
          veriteStreak = 0;
        } else {
          veriteStreak++;
        }
        lastWasAction = isAction;
      }
      expect(actions, greaterThan(0));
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
        'segment': 1,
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
        'avVideoTooLarge',
        'avWriteQuestion',
        'avWriteChallenge',
        'avIdea',
        'avPassedQuestion',
        'avActionAnswerHint',
      ];
      for (final lang in ['fr', 'ht', 'en', 'es']) {
        AppSettings.instance.language.value = lang;
        for (final key in keys) {
          expect(AppSettings.instance.t(key), isNot(key), reason: '$lang/$key');
        }
      }
      AppSettings.instance.language.value = 'fr';
    });

    test('wou: TOURNER/VIRE anndan won blan an, flèch la, SnackBar flotant',
        () {
      final src = File('lib/action_verite_page.dart').readAsStringSync();
      // Won blan an 0.32, bwat tèks la 0.24: maj chak bò.
      expect(ActionVeriteLogic.hubDiameterFactor, 0.32);
      expect(ActionVeriteLogic.spinLabelMaxWidthFactor, 0.24);
      expect(
          ActionVeriteLogic.spinLabelMaxWidthFactor <
              ActionVeriteLogic.hubDiameterFactor - 0.06,
          isTrue);
      expect(src.contains('spinLabelMaxWidthFactor'), isTrue);
      expect(src.contains('hubDiameterFactor'), isTrue);
      expect(src.contains('TextScaler.noScaling'), isTrue);
      expect(src.contains('FittedBox('), isTrue);
      expect(src.contains('fit: BoxFit.scaleDown'), isTrue);
      // Flèch jòn ak rebò blan + lonbraj.
      expect(src.contains('Icons.arrow_drop_down_rounded'), isTrue);
      expect(src.contains('color: Colors.white'), isTrue);
      // SnackBar flotant ak maj viewPadding, erè a pa kache.
      expect(src.contains('SnackBarBehavior.floating'), isTrue);
      expect(src.contains('MediaQuery.viewPaddingOf(context).bottom'), isTrue);
      expect(src.contains('PostgrestException'), isTrue);
      expect(src.contains("logError('action-verite-rpc'"), isTrue);
      expect(src.contains('showSnackBar(SnackBar('), isFalse);
      // Konsiy Aksyon an retire, repons tèks + endikatè Pase la.
      expect(src.contains('avActionHint'), isFalse);
      expect(src.contains('avActionAnswerHint'), isTrue);
      expect(src.contains('_passedCard'), isTrue);
      expect(src.contains('TextDecoration.lineThrough'), isTrue);
      // Videyo a konprese anvan upload la, limit 25 MB klè.
      expect(src.contains('KenVideoCompressor.compressTrim'), isTrue);
      expect(src.contains('action_verite_video_too_large'), isTrue);
      expect(ActionVeriteLogic.maxVideoBytes, 25 * 1024 * 1024);
      expect(ActionVeriteLogic.videoBytesAllowed(32137296), isFalse);
      expect(ActionVeriteLogic.videoBytesAllowed(1024 * 1024), isTrue);
      final svc = File('lib/action_verite_service.dart').readAsStringSync();
      expect(svc.contains('ActionVeriteUploadException'), isTrue);
      expect(svc.contains('FunctionException'), isTrue);
    });
  });
}
