import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/admin_page.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/profile_page.dart';
import 'package:ken_messenger/skeleton.dart';

void main() {
  setUp(() => AppSettings.instance.language.value = 'fr');

  test('kle createdBy/tradingTrainer nan 4 lang yo', () {
    for (final lang in ['fr', 'ht', 'en', 'es']) {
      AppSettings.instance.language.value = lang;
      expect(AppSettings.instance.t('createdBy'), isNot('createdBy'));
      expect(
        AppSettings.instance.t('tradingTrainer'),
        isNot('tradingTrainer'),
      );
    }
    AppSettings.instance.language.value = 'fr';
    expect(AppSettings.instance.t('tradingTrainer'), 'Formateur trading');
  });

  testWidgets('paj Lang: 4 drapo + 4 non', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: LanguagePage(dark: false)),
    );
    await tester.pump(const Duration(milliseconds: 900));
    for (final name in ['Français', 'Kreyòl', 'English', 'Español']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.byType(CustomPaint), findsAtLeastNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('À propos: Metellus Kendy + DG Trading klase', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AboutPage(dark: false)));
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('Ken Messenger'), findsOneWidget);
    expect(find.text('Version 1.0.5'), findsOneWidget);
    expect(find.text('Créé par'), findsOneWidget);
    expect(find.text('Metellus Kendy'), findsOneWidget);
    expect(find.text('Formateur trading'), findsOneWidget);
    expect(find.text('Développé par'), findsOneWidget);
    expect(find.text('DG Trading et Multiservices'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Centre aide: kat klase, tèks la rete', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HelpPage(dark: false)));
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.textContaining('Bienvenue dans le centre'), findsOneWidget);
    expect(find.textContaining('+ Démarrer'), findsOneWidget);
    expect(find.textContaining('DG Trading'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('panel admin: onglet Itilizatè re-louvri san ekran gri', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: AdminPanelPage(dark: false)),
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.people_alt_rounded));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    // San Supabase nan tès la: erè + re-esè parèt, pa ekran gri/vid.
    expect(find.byType(FilledButton), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.flag_rounded));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.people_alt_rounded));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('skeleton bul yo parèt', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SkeletonBubbles(dark: false)),
      ),
    );
    expect(find.byType(SkeletonBubbles), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
