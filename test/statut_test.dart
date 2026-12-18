import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/status_page.dart';

void main() {
  testWidgets('chan lejand la miltiliy, tèks long pa maske', (tester) async {
    final controller = TextEditingController(
      text: 'bonjour ${'tonk' * 30}\ndezyèm liy\ntwazyèm liy',
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Padding(
            padding: const EdgeInsets.all(18),
            child: StatusCaptionField(controller: controller, hint: 'Lejand'),
          ),
        ),
      ),
    );
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.maxLines, 4);
    expect(field.minLines, 1);
    expect(field.keyboardType, TextInputType.multiline);
    expect(tester.takeException(), isNull);
  });

  testWidgets('liy ble trim 14s la deplase ak dwèt la', (tester) async {
    double start = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Padding(
            padding: const EdgeInsets.all(22),
            child: StatefulBuilder(
              builder: (context, setState) => StatusTrimLine(
                durationSec: 42,
                startSec: start,
                onChanged: (v) => setState(() => start = v),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('14s'), findsOneWidget);
    final line = find.byKey(const ValueKey('status-trim-line'));
    final box = tester.getRect(line);
    // Tape adwat: fenèt 14 segond la deplase, li pa janm depase 42-14=28.
    await tester.tapAt(Offset(box.right - 4, box.center.dy));
    await tester.pump();
    expect(start, greaterThan(20));
    expect(start, lessThanOrEqualTo(28));
    // Glise agoch: li retounen nan kòmansman an.
    await tester.drag(line, const Offset(-600, 0));
    await tester.pump();
    expect(start, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('animasyon audio a parèt pandan l ap jwe', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: StatusVoiceWaveform(playing: true, progress: 0.5)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(StatusVoiceWaveform), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('kle pauseListen + trim 14 nan 4 lang yo', () {
    for (final lang in ['fr', 'ht', 'en', 'es']) {
      AppSettings.instance.language.value = lang;
      expect(AppSettings.instance.t('pauseListen'), isNot('pauseListen'));
      expect(AppSettings.instance.t('trimVideo'), contains('14'));
    }
    AppSettings.instance.language.value = 'fr';
  });
}
