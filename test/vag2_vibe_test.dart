import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/vibe_service.dart';
import 'package:ken_messenger/vibe_widgets.dart';

/// Vag 2 #2 — Vibe/Mood 24h: tès lojik pi a (validasyon,
/// ekspirasyon, premye mo, rediksyon map la) + bil la.
/// Okenn Supabase: sèvis la pa rele nan tès sa yo.

UserVibe _vibe({
  String userId = 'u1',
  String emoji = '🎧',
  String note = 'en studio ce soir',
  DateTime? expiresAt,
  DateTime? updatedAt,
}) {
  final now = DateTime(2026, 12, 22, 12);
  return UserVibe(
    userId: userId,
    emoji: emoji,
    note: note,
    expiresAt: expiresAt ?? now.add(const Duration(hours: 24)),
    updatedAt: updatedAt ?? now,
  );
}

Map<String, dynamic> _row(UserVibe vibe) => vibe.toRow();

void main() {
  group('VibeLogic — chips ak limit yo', () {
    test('10 emoji chips egzakteman, san doublon', () {
      expect(VibeLogic.emojis, [
        '🎧',
        '🔥',
        '💜',
        '😴',
        '🚗',
        '🎮',
        '💼',
        '☕',
        '😊',
        '🤫',
      ]);
      expect(VibeLogic.emojis.toSet().length, VibeLogic.emojis.length);
    });

    test('limit nòt la se 40, dire a se 24 èdtan', () {
      expect(VibeLogic.maxNoteLength, 40);
      expect(VibeLogic.duration, const Duration(hours: 24));
      final now = DateTime(2026, 12, 22, 12);
      expect(VibeLogic.expiresAtFrom(now), DateTime(2026, 12, 23, 12));
    });
  });

  group('VibeLogic — validasyon nòt la', () {
    test('nòt vid oswa kout valab', () {
      expect(VibeLogic.isValidNote(''), isTrue);
      expect(VibeLogic.isValidNote('   '), isTrue);
      expect(VibeLogic.isValidNote('en studio'), isTrue);
    });

    test('egzakteman 40 karaktè valab, 41 pa valab', () {
      expect(VibeLogic.isValidNote('a' * 40), isTrue);
      expect(VibeLogic.isValidNote('a' * 41), isFalse);
    });

    test('espas devan/dèyè pa konte nan limit la', () {
      expect(VibeLogic.isValidNote('  ${'a' * 40}  '), isTrue);
      expect(VibeLogic.normalizeNote('  en   studio\nce\tsoir '),
          'en studio ce soir');
    });

    test('yon emoji nan nòt la konte pou 1 karaktè', () {
      expect(VibeLogic.charLength('🎧🔥💜'), 3);
      expect(VibeLogic.isValidNote('🎧' * 40), isTrue);
      expect(VibeLogic.isValidNote('🎧' * 41), isFalse);
    });
  });

  group('VibeLogic — validasyon emoji a', () {
    test('tout chips yo valab', () {
      for (final emoji in VibeLogic.emojis) {
        expect(VibeLogic.isValidEmoji(emoji), isTrue, reason: emoji);
      }
    });

    test('emoji deyò lis la / tèks / vid pa valab pou pibliye', () {
      expect(VibeLogic.isValidEmoji('🍕'), isFalse);
      expect(VibeLogic.isValidEmoji('abc'), isFalse);
      expect(VibeLogic.isValidEmoji(''), isFalse);
      expect(VibeLogic.isValidEmoji('🎧🔥'), isFalse);
    });
  });

  group('VibeLogic.firstWords — bil la', () {
    test('de premye mo yo sèlman pa defo', () {
      expect(VibeLogic.firstWords('en studio ce soir'), 'en studio');
      expect(VibeLogic.firstWords('un deux trois quatre'), 'un deux');
    });

    test('nòt kout rete jan l ye a', () {
      expect(VibeLogic.firstWords('focus'), 'focus');
      expect(VibeLogic.firstWords('en studio'), 'en studio');
    });

    test('nòt vid / espas sèlman → chèn vid', () {
      expect(VibeLogic.firstWords(''), '');
      expect(VibeLogic.firstWords('   '), '');
    });

    test('espas doub yo netwaye anvan koupe a', () {
      expect(VibeLogic.firstWords('  en   studio  ce soir '), 'en studio');
    });

    test('maxWords personnalise', () {
      expect(VibeLogic.firstWords('un deux trois', maxWords: 1), 'un');
      expect(VibeLogic.firstWords('un deux trois', maxWords: 3),
          'un deux trois');
      expect(VibeLogic.firstWords('un deux trois', maxWords: 0), '');
    });
  });

  group('UserVibe — ekspirasyon ak tan ki rete', () {
    final now = DateTime(2026, 12, 22, 12);

    test('vibe frèch pa ekspire, remaining ≈ 24h', () {
      final vibe = _vibe();
      expect(vibe.isExpired(now), isFalse);
      expect(vibe.remaining(now), const Duration(hours: 24));
    });

    test('nan egzakteman expiresAt, vibe la ekspire (RLS > now)', () {
      final vibe = _vibe(expiresAt: now);
      expect(vibe.isExpired(now), isTrue);
      expect(vibe.remaining(now), Duration.zero);
    });

    test('apre ekspirasyon, remaining pa janm negatif', () {
      final vibe = _vibe(expiresAt: now.subtract(const Duration(hours: 3)));
      expect(vibe.isExpired(now), isTrue);
      expect(vibe.remaining(now), Duration.zero);
    });

    test('firstWords soti nan nòt la', () {
      expect(_vibe(note: 'en studio ce soir').firstWords, 'en studio');
      expect(_vibe(note: '').firstWords, '');
    });
  });

  group('VibeLogic.remainingParts — tèks « Encore X »', () {
    test('èdtan konplè yo', () {
      expect(
        VibeLogic.remainingParts(const Duration(hours: 5, minutes: 30)),
        (hours: 5, minutes: 0),
      );
      expect(
        VibeLogic.remainingParts(const Duration(hours: 23, minutes: 59)),
        (hours: 23, minutes: 0),
      );
      expect(
        VibeLogic.remainingParts(const Duration(hours: 1)),
        (hours: 1, minutes: 0),
      );
    });

    test('mwens pase 1 èdtan → minit, awondi anlè', () {
      expect(
        VibeLogic.remainingParts(const Duration(minutes: 42)),
        (hours: 0, minutes: 42),
      );
      expect(
        VibeLogic.remainingParts(const Duration(seconds: 90)),
        (hours: 0, minutes: 2),
      );
      expect(
        VibeLogic.remainingParts(const Duration(seconds: 20)),
        (hours: 0, minutes: 1),
      );
    });

    test('zewo oswa negatif → ekspire (0, 0)', () {
      expect(VibeLogic.remainingParts(Duration.zero), (hours: 0, minutes: 0));
      expect(
        VibeLogic.remainingParts(const Duration(minutes: -5)),
        (hours: 0, minutes: 0),
      );
    });
  });

  group('UserVibe.fromRow / toRow', () {
    test('ale-retou liy sèvè a konsève tout chan yo', () {
      final vibe = _vibe();
      final back = UserVibe.fromRow(_row(vibe));
      expect(back, vibe);
    });

    test('dat UTC sèvè a li kòrèkteman', () {
      final vibe = UserVibe.fromRow({
        'user_id': 'u9',
        'emoji': '🔥',
        'note': 'chaud',
        'expires_at': '2026-12-23T17:00:00.000Z',
        'updated_at': '2026-12-22T17:00:00.000Z',
      });
      expect(vibe, isNotNull);
      expect(vibe!.expiresAt.toUtc(), DateTime.utc(2026, 12, 23, 17));
      expect(vibe.note, 'chaud');
    });

    test('liy envalab → null, pa krache', () {
      expect(UserVibe.fromRow(const {}), isNull);
      expect(
        UserVibe.fromRow(const {'user_id': '', 'emoji': '🔥'}),
        isNull,
      );
      expect(
        UserVibe.fromRow(const {'user_id': 'u1', 'emoji': ''}),
        isNull,
      );
      expect(
        UserVibe.fromRow(const {
          'user_id': 'u1',
          'emoji': '🔥',
          'expires_at': 'pa-yon-dat',
        }),
        isNull,
      );
    });

    test('nòt null sou sèvè a vin chèn vid', () {
      final vibe = UserVibe.fromRow({
        'user_id': 'u1',
        'emoji': '☕',
        'note': null,
        'expires_at': '2026-12-23T12:00:00.000Z',
        'updated_at': null,
      });
      expect(vibe!.note, '');
      expect(vibe.updatedAt, vibe.expiresAt);
    });

    test('emoji deyò chips yo rete afichab (vèsyon pi nouvo)', () {
      final vibe = UserVibe.fromRow({
        'user_id': 'u1',
        'emoji': '🍕',
        'note': 'pizza',
        'expires_at': '2026-12-23T12:00:00.000Z',
        'updated_at': '2026-12-22T12:00:00.000Z',
      });
      expect(vibe!.emoji, '🍕');
    });
  });

  group('VibeLogic — rediksyon map la (fetch/realtime)', () {
    final now = DateTime(2026, 12, 22, 12);

    test('applyRow ajoute epi ranplase vibe yon moun', () {
      var vibes = VibeLogic.applyRow(const {}, _row(_vibe()), now);
      expect(vibes['u1']!.emoji, '🎧');
      vibes = VibeLogic.applyRow(
        vibes,
        _row(_vibe(emoji: '🔥', note: 'chaud')),
        now,
      );
      expect(vibes.length, 1);
      expect(vibes['u1']!.emoji, '🔥');
      expect(vibes['u1']!.note, 'chaud');
    });

    test('applyRow ak menm liy la retounen menm map la', () {
      final vibes = VibeLogic.applyRow(const {}, _row(_vibe()), now);
      final again = VibeLogic.applyRow(vibes, _row(_vibe()), now);
      expect(identical(again, vibes), isTrue);
    });

    test('applyRow yon liy ekspire retire vibe a', () {
      var vibes = VibeLogic.applyRow(const {}, _row(_vibe()), now);
      final expired = _vibe(expiresAt: now.subtract(const Duration(minutes: 1)));
      vibes = VibeLogic.applyRow(vibes, _row(expired), now);
      expect(vibes, isEmpty);
    });

    test('applyRow yon liy envalab pa chanje anyen', () {
      final vibes = VibeLogic.applyRow(const {}, _row(_vibe()), now);
      final again = VibeLogic.applyRow(vibes, const {'user_id': 'u2'}, now);
      expect(identical(again, vibes), isTrue);
    });

    test('removeUser retire sèlman moun lan', () {
      var vibes = VibeLogic.applyRow(const {}, _row(_vibe()), now);
      vibes = VibeLogic.applyRow(vibes, _row(_vibe(userId: 'u2')), now);
      vibes = VibeLogic.removeUser(vibes, 'u1');
      expect(vibes.keys, ['u2']);
      final again = VibeLogic.removeUser(vibes, 'u1');
      expect(identical(again, vibes), isTrue);
    });

    test('pruneExpired retire sèlman sa ki ekspire yo', () {
      final fresh = _vibe();
      final old = _vibe(
        userId: 'u2',
        expiresAt: now.subtract(const Duration(seconds: 1)),
      );
      final vibes = Map<String, UserVibe>.unmodifiable({
        'u1': fresh,
        'u2': old,
      });
      final pruned = VibeLogic.pruneExpired(vibes, now);
      expect(pruned.keys, ['u1']);
      final again = VibeLogic.pruneExpired(pruned, now);
      expect(identical(again, pruned), isTrue);
    });

    test('map yo pa ka modifye deyò', () {
      final vibes = VibeLogic.applyRow(const {}, _row(_vibe()), now);
      expect(() => vibes['u2'] = _vibe(userId: 'u2'), throwsUnsupportedError);
    });
  });

  group('formatVibeRemaining', () {
    final now = DateTime(2026, 12, 22, 12);

    setUp(() => AppSettings.instance.language.value = 'fr');

    // Kle vibeRemaining* yo poko nan app_settings (kowòdonatè a
    // ap ajoute yo): tès la verifye 3 ka yo bay 3 tèks diferan
    // epi pa vid, san depann de tradiksyon egzak la. Chif yo
    // menm teste nan remainingParts anwo a.
    test('èdtan / minit / ekspire bay 3 tèks diferan', () {
      final hours = formatVibeRemaining(
        _vibe(expiresAt: now.add(const Duration(hours: 5))),
        now,
      );
      final minutes = formatVibeRemaining(
        _vibe(expiresAt: now.add(const Duration(minutes: 42))),
        now,
      );
      final expired = formatVibeRemaining(
        _vibe(expiresAt: now.subtract(const Duration(hours: 1))),
        now,
      );
      expect(hours, isNotEmpty);
      expect(minutes, isNotEmpty);
      expect(expired, isNotEmpty);
      expect({hours, minutes, expired}.length, 3);
    });

    test('ekspire pa montre chif', () {
      final vibe = _vibe(expiresAt: now.subtract(const Duration(hours: 1)));
      expect(formatVibeRemaining(vibe, now), isNot(contains(RegExp(r'\d'))));
    });
  });

  group('VibeBubble — widget la', () {
    testWidgets('montre emoji a ak premye mo yo', (tester) async {
      final vibe = _vibe(
        expiresAt: DateTime.now().add(const Duration(hours: 5)),
      );
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: Center(child: VibeBubble(vibe: vibe)))),
      );
      expect(find.text('🎧'), findsOneWidget);
      expect(find.text('en studio'), findsOneWidget);
    });

    testWidgets('nòt vid → emoji a sèlman', (tester) async {
      final vibe = _vibe(
        note: '',
        expiresAt: DateTime.now().add(const Duration(hours: 5)),
      );
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: Center(child: VibeBubble(vibe: vibe)))),
      );
      expect(find.text('🎧'), findsOneWidget);
      expect(find.byType(Text), findsOneWidget);
    });

    testWidgets('vibe ekspire pa montre anyen', (tester) async {
      final vibe = _vibe(
        expiresAt: DateTime.now().subtract(const Duration(hours: 1)),
      );
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: Center(child: VibeBubble(vibe: vibe)))),
      );
      expect(find.text('🎧'), findsNothing);
    });

    testWidgets('san onTap, klik la pase anba bil la (statut la)',
        (tester) async {
      var avatarTaps = 0;
      final vibe = _vibe(
        expiresAt: DateTime.now().add(const Duration(hours: 5)),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  GestureDetector(
                    onTap: () => avatarTaps++,
                    child: Container(width: 80, height: 80, color: Colors.blue),
                  ),
                  VibeBubble(vibe: vibe),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('🎧'), warnIfMissed: false);
      expect(avatarTaps, 1);
    });

    testWidgets('ak onTap, se bil la ki pran klik la', (tester) async {
      var bubbleTaps = 0;
      var avatarTaps = 0;
      final vibe = _vibe(
        expiresAt: DateTime.now().add(const Duration(hours: 5)),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  GestureDetector(
                    onTap: () => avatarTaps++,
                    child: Container(width: 80, height: 80, color: Colors.blue),
                  ),
                  VibeBubble(vibe: vibe, onTap: () => bubbleTaps++),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('🎧'), warnIfMissed: false);
      expect(bubbleTaps, 1);
      expect(avatarTaps, 0);
    });
  });

  group('Mood Glow chanje enstantaneman + ekspirasyon 24h', () {
    test('normalizeGlow: or vin gold sèvè a aksepte, lòt yo rete', () {
      expect(VibeLogic.normalizeGlow('or'), 'gold');
      expect(VibeLogic.normalizeGlow('gold'), 'gold');
      expect(VibeLogic.normalizeGlow('rose'), 'rose');
      expect(VibeLogic.normalizeGlow('bleu'), 'bleu');
      expect(VibeLogic.normalizeGlow(null), isNull);
    });

    test('chanje koulè plizyè fwa pandan 24h a, dènye a genyen', () {
      final now = DateTime(2027, 1, 1, 12);
      var vibes = <String, UserVibe>{};
      for (final glow in ['gold', 'rose', 'bleu', 'gold']) {
        vibes = VibeLogic.applyRow(vibes, {
          'user_id': 'u1',
          'emoji': '🤫',
          'note': 'bon bagay',
          'glow': glow,
          'expires_at': now.add(const Duration(hours: 24)).toIso8601String(),
          'updated_at': now.toIso8601String(),
        }, now);
        expect(vibes['u1']!.glow, glow);
      }
    });

    test('apre 24h vibe la ekspire epi prune retire l A/B', () {
      final start = DateTime(2027, 1, 1, 12);
      final vibe = UserVibe(
        userId: 'u1',
        emoji: '🤫',
        note: 'bon bagay',
        glow: 'rose',
        expiresAt: VibeLogic.expiresAtFrom(start),
        updatedAt: start,
      );
      expect(vibe.isExpired(start.add(const Duration(hours: 23, minutes: 59))), isFalse);
      expect(vibe.isExpired(start.add(const Duration(hours: 24))), isTrue);
      final pruned = VibeLogic.pruneExpired(
          {'u1': vibe}, start.add(const Duration(hours: 24, seconds: 1)));
      expect(pruned.containsKey('u1'), isFalse);
    });
  });
}
