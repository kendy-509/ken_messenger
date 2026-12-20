import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';

void main() {
  group('Balon stab + Plus de jeux (Kendy 2026-12-20)', () {
    test('moreGames tradui nan 4 lang yo', () {
      final expected = {
        'fr': 'Plus de jeux',
        'ht': 'Plis jwèt',
        'en': 'More games',
        'es': 'Más juegos',
      };
      expected.forEach((lang, text) {
        AppSettings.instance.language.value = lang;
        expect(AppSettings.instance.t('moreGames'), text, reason: lang);
      });
      AppSettings.instance.language.value = 'fr';
    });

    test('Balon: pa gen ListView nan branch li a, chan an stab', () {
      final page = File('lib/game_page.dart').readAsStringSync();
      final start = page.indexOf('if (s.isBalon &&');
      final end = page.indexOf('return ListView(', start);
      expect(start, greaterThanOrEqualTo(0));
      expect(end, greaterThan(start));
      final branch = page.substring(start, end);
      expect(branch.contains('ListView'), isFalse);
      expect(branch.contains('Expanded('), isTrue);
      expect(branch.contains('BalonTable('), isTrue);
      // Quitter la partie rete nòmal anlè a.
      expect(page.contains("t('gameLeave')"), isTrue);
    });

    test('Balon: sèn lan pran wotè disponib la, pa 520 fiks', () {
      final balon = File('lib/balon_page.dart').readAsStringSync();
      expect(balon.contains('Expanded(child: _scene(st))'), isTrue);
      expect(balon.contains('constraints.maxHeight.isFinite'), isTrue);
    });

    test('tout jwèt yo: bouton anba a se moreGames, pa games', () {
      final page = File('lib/game_page.dart').readAsStringSync();
      expect(page.contains("t('moreGames')"), isTrue);
      expect(page.contains("ghost(t('games')"), isFalse);
      expect(page.contains("child: Text(t('games')"), isFalse);
      // Tit anlè a rete « Jeux » jan l ye a.
      expect(page.contains("title: Text(t('games')"), isTrue);
    });
  });
}
