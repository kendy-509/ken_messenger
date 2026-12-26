import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/emoji_3d.dart';
import 'package:ken_messenger/status_page.dart';

void main() {
  testWidgets('ti emoji a mete emoji nan chan lejand lan', (tester) async {
    final controller = TextEditingController(text: 'Bonjou ');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatusCaptionField(controller: controller, hint: 'Lejand'),
      ),
    ));
    await tester.tap(find.byIcon(Icons.emoji_emotions_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate((w) => w is KenEmoji3D && w.emoji == '😂'));
    await tester.pump();
    expect(controller.text, 'Bonjou 😂');
    await tester.tap(find.byWidgetPredicate((w) => w is KenEmoji3D && w.emoji == '❤️'));
    await tester.pump();
    expect(controller.text, 'Bonjou 😂❤️');
  });
}
