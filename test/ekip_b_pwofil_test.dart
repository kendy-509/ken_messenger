import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/contacts_page.dart';

/// Ekip B — PWOFIL A↔B pwen 10-12.
void main() {
  group('Pwen 10: kolòn rekèt kontak B', () {
    test('menm kolòn idantite ak A', () {
      for (final column in const [
        'bio',
        'aura_id',
        'triptych_urls',
        'birthday_day',
        'birthday_month',
      ]) {
        expect(kenContactProfileColumns, contains(column));
      }
    });
  });

  group('Pwen 11: anivèsè san ane', () {
    test('jodi a = 0, demen = 1, nan 3 jou = 3, nan 4 jou = 4', () {
      final now = DateTime(2026, 12, 31);
      expect(kenBirthdayDaysUntil(31, 12, now: now), 0);
      expect(kenBirthdayDaysUntil(1, 1, now: now), 1);
      expect(kenBirthdayDaysUntil(3, 1, now: now), 3);
      expect(kenBirthdayDaysUntil(4, 1, now: now), 4);
    });

    test('29 fevriye tonbe 28 fevriye ane pa bisektil, envalid = null', () {
      expect(
        kenBirthdayDaysUntil(29, 2, now: DateTime(2027, 2, 27)),
        1,
      );
      expect(kenBirthdayDaysUntil(null, 2), isNull);
      expect(kenBirthdayDaysUntil(32, 2), isNull);
      expect(kenBirthdayDaysUntil(1, 13), isNull);
    });
  });

  Widget card(Map<String, dynamic> profile, {VoidCallback? onLetter}) {
    return MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: KenIdentityCard(
            dark: false,
            name: 'Patricia',
            subtitle: '+509 0000 0000',
            profile: profile,
            userId: 'user-b',
            onSendLetter: onLetter,
          ),
        ),
      ),
    );
  }

  testWidgets(
      'Kat Idantite: bio anndan, Aura Or (pa ID brut), '
      'anivèsè + Bientôt + bouton lèt', (tester) async {
    final now = DateTime.now();
    final soon = now.add(const Duration(days: 2));
    var letterTaps = 0;
    await tester.pumpWidget(card({
      'bio': 'Mwen renmen mizik ayisyen.',
      'aura_id': 'gold',
      'birthday_day': soon.day,
      'birthday_month': soon.month,
    }, onLetter: () => letterTaps++));
    await tester.pump();

    expect(find.text('Mwen renmen mizik ayisyen.'), findsOneWidget);
    expect(find.textContaining('Aura Or'), findsOneWidget);
    expect(find.textContaining('gold'), findsNothing);
    expect(find.textContaining('🎂 Bientôt'), findsOneWidget);
    expect(find.text('Envoyer une lettre'), findsOneWidget);
    // 1 foto / okenn triptych = avatar nòmal, pa carousel.
    expect(find.byType(PageView), findsNothing);

    await tester.tap(find.text('Envoyer une lettre'));
    expect(letterTaps, 1);
  });

  testWidgets(
      'Bio vid kache, aura enkoni pa montre ID brut, '
      'anivèsè lwen san bouton lèt', (tester) async {
    final far = DateTime.now().add(const Duration(days: 30));
    await tester.pumpWidget(card({
      'bio': '   ',
      'aura_id': 'id_brut_enkoni',
      'birthday_day': far.day,
      'birthday_month': far.month,
    }, onLetter: () {}));
    await tester.pump();

    expect(find.textContaining('Aura'), findsNothing);
    expect(find.textContaining('id_brut_enkoni'), findsNothing);
    expect(find.textContaining('Bientôt'), findsNothing);
    expect(find.text('Envoyer une lettre'), findsNothing);
    // Liy anivèsè diskrè a rete (jou/mwa san ane).
    expect(find.textContaining('🎂 ${far.day} '), findsOneWidget);
  });

  testWidgets('2 foto triptych = carousel PageView ak pwen', (tester) async {
    await tester.pumpWidget(card({
      'triptych_urls': ['r2://avatar/a/1.jpg', 'r2://avatar/a/2.jpg'],
    }));
    await tester.pump();
    expect(find.byType(PageView), findsOneWidget);
  });

  testWidgets('1 foto triptych = avatar nòmal, pa carousel', (tester) async {
    await tester.pumpWidget(card({
      'triptych_urls': ['r2://avatar/a/1.jpg'],
    }));
    await tester.pump();
    expect(find.byType(PageView), findsNothing);
  });
}
