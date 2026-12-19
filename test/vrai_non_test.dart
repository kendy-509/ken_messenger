import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';

/// Koreksyon non Vrai Amour (2026-12-19): jwèt la rekonèt chak
/// moun ak non anrejistre li, san janm di « Vous » kòm non oswa
/// adrè jwè a. Tès sa yo verifye tèks 4 lang yo ak ranplasman
/// non yo toude bò yo (Kendy / Bernard).
void main() {
  final settings = AppSettings.instance;

  tearDown(() => settings.language.value = 'fr');

  test('liy tou a pote non moun k ap chwazi a nan 4 lang yo', () {
    for (final lang in ['fr', 'ht', 'en', 'es']) {
      settings.language.value = lang;
      final template = settings.t('vraiYourTurn');
      expect(template, contains('{name}'), reason: lang);
      for (final name in ['Kendy', 'Bernard']) {
        final line = template.replaceAll('{name}', name);
        expect(line, startsWith(name), reason: '$lang/$name');
        expect(line, isNot(contains('{name}')), reason: '$lang/$name');
      }
    }
  });

  test('okenn « Vous » kòm adrè jwè a nan tèks Vrai Amour yo', () {
    const banned = [
      'vous',
      'votre',
      'your turn',
      'your partner',
      'tu turno',
      'tu pareja',
      'tou pa w',
    ];
    for (final lang in ['fr', 'ht', 'en', 'es']) {
      settings.language.value = lang;
      for (final key in ['vraiYourTurn', 'vraiSubtitle']) {
        final text = settings.t(key).toLowerCase();
        for (final word in banned) {
          expect(text, isNot(contains(word)), reason: '$lang/$key/$word');
        }
      }
    }
  });

  test('kesyon an pale ak toude non yo, toude bò yo', () {
    // Menm ranplasman ak vrai_page: [Ton prénom] = moun k ap
    // chwazi a, [Son prénom] = patnè a, prefiks = non chwazi a.
    String question(String me, String other, bool iChoose) {
      final chooser = iChoose ? me : other;
      final partner = iChoose ? other : me;
      final q = "Qu'est-ce qui te fait fondre chez [Son prénom] ?"
          .replaceAll('[Son prénom]', partner)
          .replaceAll('[Ton prénom]', chooser);
      return '$chooser, ${q[0].toLowerCase()}${q.substring(1)}';
    }

    // Telefòn Kendy a, se tou Kendy: kesyon an pale ak Kendy,
    // sou Bernard.
    final kendySide = question('Kendy', 'Bernard', true);
    expect(kendySide, startsWith('Kendy,'));
    expect(kendySide, contains('Bernard'));
    expect(kendySide, isNot(contains('Vous')));

    // Telefòn Bernard la, se tou Kendy: kesyon an pale ak Kendy,
    // sou Bernard, san « Vous » bò Bernard non plis.
    final bernardSide = question('Bernard', 'Kendy', false);
    expect(bernardSide, kendySide);

    // Tou Bernard: kesyon an pale ak Bernard, sou Kendy, toude bò.
    final bernardTurn = question('Bernard', 'Kendy', true);
    expect(bernardTurn, startsWith('Bernard,'));
    expect(bernardTurn, contains('Kendy'));
    expect(question('Kendy', 'Bernard', false), bernardTurn);
  });
}
