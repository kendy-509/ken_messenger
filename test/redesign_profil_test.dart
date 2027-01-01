import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/contacts_page.dart';
import 'package:ken_messenger/ken_features.dart';

/// Redesign Kat Profil (2026-12-31): avatar won, Aura fen,
/// carousel nan sèk, yerachi pwòp, lang 100%.
void main() {
  Widget card(Map<String, dynamic> profile) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: KenIdentityCard(
              dark: false,
              name: 'Kendy',
              subtitle: '+509 0000 0000',
              profile: profile,
              userId: 'user-a',
            ),
          ),
        ),
      );

  testWidgets('2 foto: PageView nan sèk won, pwen fen, pa gwo kare',
      (tester) async {
    await tester.pumpWidget(card({
      'bio': 'Trader',
      'aura_id': 'emeraude',
      'triptych_urls': ['r2://avatar/a/1.jpg', 'r2://avatar/a/2.jpg'],
      'birthday_day': 24,
      'birthday_month': 12,
    }));
    await tester.pump();
    expect(find.byType(KenRoundPhotoCarousel), findsOneWidget);
    expect(find.byType(PageView), findsOneWidget);
    expect(find.byType(ClipOval), findsWidgets);
    expect(find.byType(KenAuraRing), findsOneWidget);
    // Meta 1 liy: anivèsè + Aura ansanm, pa pil apa.
    expect(find.textContaining('Aura Émeraude'), findsOneWidget);
    expect(find.textContaining('24'), findsWidgets);
    // Bio pa italik.
    final bio = tester.widget<Text>(find.text('Trader'));
    expect(bio.style?.fontStyle, isNot(FontStyle.italic));
    // Slide: dezyèm foto a.
    await tester.drag(find.byType(PageView), const Offset(-160, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PageView), findsOneWidget);
  });

  testWidgets('1 foto: avatar won 110, pa carousel', (tester) async {
    await tester.pumpWidget(card({'aura_id': 'violet'}));
    await tester.pump();
    expect(find.byType(PageView), findsNothing);
    final avatar = tester.widget<PersonAvatar>(find.byType(PersonAvatar));
    expect(avatar.radius, 55);
  });

  testWidgets('Discussions: bag Aura 2px sou avatar la', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: PersonTile(
          dark: false,
          name: 'Kouz',
          phone: '+509 0000 0000',
          discussionRow: true,
          auraId: 'violet',
        ),
      ),
    ));
    await tester.pump();
    final ring = tester.widget<KenAuraRing>(find.byType(KenAuraRing));
    expect(ring.width, 2);
    expect(ring.colors, isNotNull);
  });

  test('lang fonksyon yo: fr 100% fransè, ht 100% kreyòl', () {
    AppSettings.instance.language.value = 'fr';
    expect(kenScratchName(), 'Gratter pour voir');
    expect(kenLetterName(), 'Lettre qui Respire');
    expect(kenPromiseName(), 'Carte Promesse');
    expect(kenAmbianceName(), 'Ambiance 24h');
    AppSettings.instance.language.value = 'ht';
    expect(kenScratchName(), 'Gratter pou wè');
    expect(kenLetterName(), 'Lèt ki Respire');
    expect(kenPromiseName(), 'Kat Pwomès');
    expect(kenAmbianceName(), 'Anbyans 24h');
    AppSettings.instance.language.value = 'fr';
  });
}
