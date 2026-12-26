import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/contacts_page.dart';

void main() {
  testWidgets('Composer: klavye + chan tape + bouton yo', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: DialerPage(dark: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Composer un numéro'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Numéro de téléphone'), findsOneWidget);
    for (final k in ['1', '5', '9', '+', '0']) {
      expect(find.text(k), findsOneWidget);
    }
    expect(find.byIcon(Icons.backspace_outlined), findsOneWidget);
    expect(find.text('Appel'), findsOneWidget);
    expect(find.text('Vidéo'), findsOneWidget);
    expect(find.text('Message'), findsOneWidget);
    // Yerachi: Appel prensipal anlè plen lajè, Vidéo ak
    // Message segondè an ranje anba l, menm wotè.
    final appelY = tester.getTopLeft(find.text('Appel')).dy;
    final videoY = tester.getTopLeft(find.text('Vidéo')).dy;
    final messageY = tester.getTopLeft(find.text('Message')).dy;
    expect(appelY < videoY, isTrue);
    expect((videoY - messageY).abs(), lessThan(2));

    // Klavye paj la ekri nan chan an
    await tester.tap(find.text('5'));
    await tester.tap(find.text('3'));
    await tester.pump();
    expect(find.text('53'), findsOneWidget);

    // Ti kwa efase a nan klavye a efase dènye chif la
    await tester.tap(find.byIcon(Icons.backspace_outlined));
    await tester.pump();
    expect(find.text('5'), findsWidgets);
    expect(find.text('53'), findsNothing);

    // Afichaj la montre nimewo tape a sèlman
    await tester.tap(find.text('+'));
    await tester.tap(find.text('9'));
    await tester.pump();
    expect(find.text('5+9'), findsOneWidget);

    // Klavye telefòn louvri: anyen pa kouvri, pa gen overflow
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.backspace_outlined), findsOneWidget);
    expect(find.text('Appel'), findsOneWidget);
  });

  testWidgets('Pwofil an gran plan: foto, non, nimewo, flèch', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PersonProfilePage(
          dark: false,
          name: 'Patricia',
          phone: '+50935340708',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Patricia'), findsOneWidget);
    expect(find.text('+50935340708'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    expect(find.byIcon(Icons.chat_bubble_rounded), findsOneWidget);
    expect(find.byIcon(Icons.call_rounded), findsOneWidget);
  });
}
