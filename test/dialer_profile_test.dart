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
    expect(find.byType(TextField), findsOneWidget);
    for (final k in ['1', '5', '9', '+', '0']) {
      expect(find.text(k), findsOneWidget);
    }
    expect(find.byIcon(Icons.backspace_outlined), findsOneWidget);
    expect(find.text('Appel'), findsOneWidget);
    expect(find.text('Vidéo'), findsOneWidget);
    expect(find.text('Message'), findsOneWidget);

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

    // Tape ak klavye telefòn lan tou
    await tester.enterText(find.byType(TextField), '+5093534');
    await tester.pump();
    expect(find.text('+5093534'), findsOneWidget);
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
