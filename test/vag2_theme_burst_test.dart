import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/chat_theme_service.dart';
import 'package:ken_messenger/emoji_3d.dart';
import 'package:ken_messenger/emoji_burst.dart';

void main() {
  group('ChatTheme katalòg', () {
    test('8 tèm, id inik, nan lòd yo mande a', () {
      expect(chatThemes.length, 8);
      expect(
        chatThemes.map((t) => t.id).toList(),
        [
          'default',
          'noir',
          'bleu_nuit',
          'coucher',
          'emeraude',
          'lavande',
          'rose',
          'minuit_gold',
        ],
      );
      expect(chatThemes.map((t) => t.id).toSet().length, 8);
    });

    test('chak tèm gen gradient 2+ koulè ak tout koulè bul yo', () {
      for (final theme in chatThemes) {
        expect(theme.backgroundColors.length, greaterThanOrEqualTo(2),
            reason: theme.id);
        expect(theme.fallbackName, isNotEmpty, reason: theme.id);
        expect(theme.nameKey, startsWith('theme'), reason: theme.id);
      }
    });

    test('non fransè yo jan yo mande a', () {
      expect(
        chatThemes.map((t) => t.fallbackName).toList(),
        [
          'Par défaut',
          'Noir Classic',
          'Bleu Nuit',
          'Coucher de Soleil',
          'Émeraude',
          'Lavande',
          'Rose Koup',
          'Minuit Gold',
        ],
      );
    });

    test('tèm pa defò a = koulè app aktyèl yo (bul nwa/blan, ble)', () {
      final theme = themeById('default');
      expect(theme.bubbleMine, const Color(0xFF111114));
      expect(theme.bubbleOther, Colors.white);
      expect(theme.accent, const Color(0xFF2F7CF6));
      expect(theme.textOnMine, Colors.white);
      // Mòd sombre: fon an chanje sèlman pou tèm pa defò a.
      expect(theme.backgroundFor(dark: true),
          isNot(theme.backgroundFor(dark: false)));
      final noir = themeById('noir');
      expect(noir.backgroundFor(dark: true), noir.backgroundFor(dark: false));
    });
  });

  group('themeById / encode / decode', () {
    test('id valab retounen tèm li', () {
      expect(themeById('emeraude').fallbackName, 'Émeraude');
      expect(themeById('minuit_gold').id, 'minuit_gold');
    });

    test('id enkoni/null/vid tonbe sou pa defò a', () {
      expect(themeById('pa-egziste').id, 'default');
      expect(themeById(null).id, 'default');
      expect(themeById('').id, 'default');
    });

    test('encode/decode mesaj sistèm lan', () {
      expect(themeMessageKind, 'theme');
      expect(encodeThemeMessage('rose'), 'rose');
      expect(encodeThemeMessage('enkoni'), 'default');
      expect(decodeThemeMessage('bleu_nuit'), 'bleu_nuit');
      expect(decodeThemeMessage(' bleu_nuit '), 'bleu_nuit');
      expect(decodeThemeMessage('salut'), isNull);
      expect(decodeThemeMessage(''), isNull);
    });

    test('themeChangedLabel: fallback fransè + kle tradwi', () {
      String noKeys(String key) => key;
      expect(
        themeChangedLabel(name: 'Kendy', themeId: 'emeraude', t: noKeys),
        'Kendy a changé le thème en Émeraude',
      );
      String withKeys(String key) => switch (key) {
            'themeChangedBy' => '{name} chanje tèm lan an {theme}',
            'themeLavande' => 'Lavann',
            _ => key,
          };
      expect(
        themeChangedLabel(name: 'Patricia', themeId: 'lavande', t: withKeys),
        'Patricia chanje tèm lan an Lavann',
      );
    });
  });

  group('isSingleEmoji', () {
    test('emoji sèl yo pase', () {
      for (final emoji in ['❤️', '🔥', '🎉', '😂', '😍', '👏', '🎂']) {
        expect(isSingleEmoji(emoji), isTrue, reason: emoji);
      }
    });

    test('fòm espesyal yo pase: san VS16, po, drapo, keycap, ZWJ', () {
      expect(isSingleEmoji('❤'), isTrue);
      expect(isSingleEmoji('👍🏽'), isTrue);
      expect(isSingleEmoji('🇭🇹'), isTrue);
      expect(isSingleEmoji('1️⃣'), isTrue);
      expect(isSingleEmoji('👨‍👩‍👧'), isTrue);
      expect(isSingleEmoji(' ⭐ '), isTrue);
    });

    test('tèks / plizyè emoji / vid pa pase', () {
      expect(isSingleEmoji(''), isFalse);
      expect(isSingleEmoji('   '), isFalse);
      expect(isSingleEmoji('a'), isFalse);
      expect(isSingleEmoji('5'), isFalse);
      expect(isSingleEmoji('❤️❤️'), isFalse);
      expect(isSingleEmoji('salut ❤️'), isFalse);
      expect(isSingleEmoji('❤️ salut'), isFalse);
      expect(isSingleEmoji('!!'), isFalse);
    });

    test('singleEmojiOf netwaye espas yo', () {
      expect(singleEmojiOf('  🔥 '), '🔥');
      expect(singleEmojiOf('🔥🔥'), isNull);
      expect(singleEmojiOf('bonjou'), isNull);
    });
  });

  group('shouldBurst / burstEmojis', () {
    test('lis la gen 7 emoji yo mande yo', () {
      for (final emoji in ['❤️', '🔥', '🎉', '😂', '😍', '👏', '🎂']) {
        expect(burstEmojis, contains(emoji), reason: emoji);
        expect(shouldBurst(emoji), isTrue, reason: emoji);
      }
    });

    test('❤ san varyasyon eksploze tou; lòt emoji/tèks non', () {
      expect(shouldBurst('❤'), isTrue);
      expect(shouldBurst('🍕'), isTrue); // tout emoji (1.0.8+11)
      expect(shouldBurst('❤️❤️'), isFalse);
      expect(shouldBurst('mwen renmen w ❤️'), isFalse);
    });
  });

  group('burstParticleSpecs', () {
    test('kantite klanpe 12..18', () {
      expect(burstParticleSpecs(seed: 1, count: 4).length, 12);
      expect(burstParticleSpecs(seed: 1, count: 99).length, 18);
      expect(burstParticleSpecs(seed: 1).length, 16);
    });

    test('detèminis: menm seed = menm patikil', () {
      final a = burstParticleSpecs(seed: 42);
      final b = burstParticleSpecs(seed: 42);
      for (var i = 0; i < a.length; i++) {
        expect(a[i].x, b[i].x);
        expect(a[i].size, b[i].size);
        expect(a[i].delay, b[i].delay);
      }
      final c = burstParticleSpecs(seed: 43);
      expect(c.first.x, isNot(a.first.x));
    });

    test('valè yo nan limit yo', () {
      for (final spec in burstParticleSpecs(seed: 7, count: 18)) {
        expect(spec.x, inInclusiveRange(0.0, 1.0));
        expect(spec.size, inInclusiveRange(22, 42));
        expect(spec.delay, inInclusiveRange(0.0, 0.35));
        expect(spec.rise, inInclusiveRange(0.55, 0.85));
      }
    });
  });

  group('widgets', () {
    testWidgets('ThemedChatBackground montre child la', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ThemedChatBackground(
            theme: themeById('bleu_nuit'),
            child: const Text('diskisyon'),
          ),
        ),
      );
      expect(find.text('diskisyon'), findsOneWidget);
      expect(find.byType(AnimatedContainer), findsOneWidget);
    });

    testWidgets('eksplozyon an parèt epi disparèt', (tester) async {
      final controller = EmojiBurstController();
      await tester.pumpWidget(
        MaterialApp(
          home: EmojiBurstOverlay(
            controller: controller,
            child: const SizedBox.expand(child: Text('chat')),
          ),
        ),
      );
      expect(find.byWidgetPredicate((w) => w is KenEmoji3D && w.emoji == '🔥'), findsNothing);
      controller.burst('🔥');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byWidgetPredicate((w) => w is KenEmoji3D && w.emoji == '🔥'), findsWidgets);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byWidgetPredicate((w) => w is KenEmoji3D && w.emoji == '🔥'), findsNothing);
      controller.dispose();
    });

    testWidgets('burst ak tèks pa deklanche anyen', (tester) async {
      final controller = EmojiBurstController();
      await tester.pumpWidget(
        MaterialApp(
          home: EmojiBurstOverlay(
            controller: controller,
            child: const SizedBox.expand(),
          ),
        ),
      );
      controller.burst('salut');
      controller.burst('🔥🔥');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byWidgetPredicate((w) => w is KenEmoji3D && w.emoji == '🔥'), findsNothing);
      controller.dispose();
    });

    testWidgets('disableAnimations koupe eksplozyon an', (tester) async {
      final controller = EmojiBurstController();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: EmojiBurstOverlay(
              controller: controller,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      controller.burst('🎉');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byWidgetPredicate((w) => w is KenEmoji3D && w.emoji == '🎉'), findsNothing);
      controller.dispose();
    });

    testWidgets('picker a montre 8 tèm yo ak non yo', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showThemePicker(context, 'conv-1', 'emeraude'),
                child: const Text('louvri'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('louvri'));
      await tester.pumpAndSettle();
      expect(find.text('Thème de la discussion'), findsOneWidget);
      for (final theme in chatThemes) {
        // Griy la montre non kout « Soleil » pou pa koupe.
        final label =
            theme.id == 'coucher' ? 'Soleil' : theme.fallbackName;
        expect(find.text(label), findsOneWidget, reason: theme.id);
      }
      // Tèm aktyèl la (emeraude) gen koche seleksyon an.
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    });
  });
}
