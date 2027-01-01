import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/contacts_page.dart';
import 'package:ken_messenger/ken_features.dart';

/// Règ lang Kendy (Travay C): lè APK chanje lang, TOUT fonksyon
/// Travay C yo chanje lang tou (fr/ht/en/es), san melanj. Non mak
/// yo (Gratter pou wè, Lèt ki Respire, Kat Pwomès, Lis a Koche
/// Live, Moments Or, Chronologie, Anbyans) rete menm jan.
void main() {
  tearDown(() => AppSettings.instance.language.value = 'fr');

  test('kenTr4: 4 lang, okenn tonbe fransè', () {
    const expected = {
      'fr': 'Bonjour',
      'ht': 'Bonjou',
      'en': 'Hello',
      'es': 'Hola',
    };
    for (final e in expected.entries) {
      AppSettings.instance.language.value = e.key;
      expect(kenTr4('Bonjour', 'Bonjou', 'Hello', 'Hola'), e.value);
    }
  });

  test('aperçu kind + aura + dat + erè nan 4 lang', () {
    const promise = {
      'fr': '🤝 Promesse : M ap vini',
      'ht': '🤝 Pwomès : M ap vini',
      'en': '🤝 Promise : M ap vini',
      'es': '🤝 Promesa : M ap vini',
    };
    const checklist = {
      'fr': '✅ Liste : Mache',
      'ht': '✅ Lis : Mache',
      'en': '✅ List : Mache',
      'es': '✅ Lista : Mache',
    };
    const rose = {'fr': 'Rose', 'ht': 'Woz', 'en': 'Pink', 'es': 'Rosa'};
    const label = {
      'fr': '24 décembre',
      'ht': '24 desanm',
      'en': 'December 24',
      'es': '24 diciembre',
    };
    for (final lang in ['fr', 'ht', 'en', 'es']) {
      AppSettings.instance.language.value = lang;
      expect(kenKindPreview('promise', '{"title":"M ap vini"}'), promise[lang]);
      expect(kenKindPreview('checklist', '{"title":"Mache"}'), checklist[lang]);
      // Non fonksyon yo swiv lang la (zero melanj).
      expect(kenKindPreview('scratch', '{}'), '✨ ${kenScratchName()}');
      expect(kenKindPreview('letter', '{}'), '💌 ${kenLetterName()}');
      expect(kenAuraLabel('rose'), rose[lang]);
      expect(kenAuraLabel('violet'), isNot('violet'));
      expect(kenAnniversaryLabel(24, 12), label[lang]);
      expect(
          kenFeatureError(Exception('x')),
          startsWith(lang == 'ht'
              ? 'Erè'
              : lang == 'fr'
                  ? 'Erreur'
                  : 'Error'));
    }
  });

  testWidgets('kat Pwomès + Lis: eta/bouton/eta vid tradui (en, es)',
      (tester) async {
    for (final (lang, pending, empty, add) in [
      ('en', 'Pending', 'No items yet — add the first one ✨', 'Add'),
      (
        'es',
        'En espera',
        'Aún no hay elementos — añade el primero ✨',
        'Añadir'
      ),
      ('ht', 'N ap tann', 'Poko gen eleman — ajoute premye a ✨', 'Ajoute'),
    ]) {
      AppSettings.instance.language.value = lang;
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(lang),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: Column(children: [
              KenPromiseCard(body: '{"title":"M ap vini"}', mine: false),
              KenChecklistCard(body: '{"title":"Mache"}', mine: false),
            ]),
          ),
        ),
      ));
      await tester.pump();
      expect(find.text(pending), findsOneWidget, reason: lang);
      expect(find.text(empty), findsOneWidget, reason: lang);
      expect(find.text(add), findsOneWidget, reason: lang);
      expect(find.text('🤝 ${kenPromiseName()}'), findsOneWidget,
          reason: lang);
    }
  });

  testWidgets('fèy Moments: tit + deskripsyon tradui, zero melanj',
      (tester) async {
    const expected = {
      'ht': ('✨ Moman & plis', 'Moman pou viv a de', 'Pin sou Foto'),
      'en': ('✨ Moments & more', 'Moments to share together', 'Photo Pin'),
      'es': (
        '✨ Momentos y más',
        'Momentos para vivir en pareja',
        'Pin en la foto'
      ),
    };
    for (final e in expected.entries) {
      AppSettings.instance.language.value = e.key;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  showKenFeaturesSheet(ctx, conversationId: 'c1', dark: false),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text(e.value.$1), findsOneWidget, reason: e.key);
      expect(find.text(e.value.$2), findsOneWidget, reason: e.key);
      expect(find.text(kenScratchName()), findsOneWidget, reason: e.key);
      expect(find.text(kenLetterName()), findsOneWidget, reason: e.key);
      expect(find.text(kenPromiseName()), findsOneWidget, reason: e.key);
      expect(find.text(kenChecklistName()), findsOneWidget, reason: e.key);
      await tester.scrollUntilVisible(find.text(e.value.$3), 120,
          scrollable: find.byType(Scrollable).first);
      expect(find.text(e.value.$3), findsOneWidget, reason: e.key);
      expect(find.text(kenGoldenName()), findsOneWidget, reason: e.key);
      expect(find.text(kenAmbianceName()), findsOneWidget, reason: e.key);
      // Fèmen fèy la anvan pwochen lang la.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Mon univers / Badges tradui (es, ht)', (tester) async {
    const expected = {
      'es': ('✨ Mi universo', 'Gestionar mi universo', 'Insignias'),
      'ht': ('✨ Inivè mwen', 'Jere inivè m', 'Badj'),
      'en': ('✨ My universe', 'Manage my universe', 'Badges'),
    };
    for (final e in expected.entries) {
      AppSettings.instance.language.value = e.key;
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(e.key),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: KenUniverseSection(dark: false, profile: {'id': ''}),
          ),
        ),
      ));
      await tester.pump();
      expect(find.text(e.value.$1), findsOneWidget, reason: e.key);
      expect(find.text(e.value.$2), findsOneWidget, reason: e.key);
      expect(find.text(e.value.$3), findsOneWidget, reason: e.key);
    }
  });

  testWidgets('KenIdentityCard: Bientôt + bouton lèt tradui (en, es)',
      (tester) async {
    final soon = DateTime.now().add(const Duration(days: 2));
    const expected = {
      'en': ('🎂 Soon', 'Send a letter'),
      'es': ('🎂 Pronto', 'Enviar una carta'),
      'ht': ('🎂 Byento', 'Voye yon lèt'),
    };
    for (final e in expected.entries) {
      AppSettings.instance.language.value = e.key;
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(e.key),
        home: Scaffold(
          body: SingleChildScrollView(
            child: KenIdentityCard(
              dark: false,
              name: 'Patricia',
              profile: {
                'aura_id': 'rose',
                'birthday_day': soon.day,
                'birthday_month': soon.month,
              },
              userId: 'user-b',
              onSendLetter: () {},
            ),
          ),
        ),
      ));
      await tester.pump();
      expect(find.text(e.value.$1), findsOneWidget, reason: e.key);
      expect(find.text(e.value.$2), findsOneWidget, reason: e.key);
    }
  });
}
