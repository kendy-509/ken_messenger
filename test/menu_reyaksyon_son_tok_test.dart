import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/call_tone_player.dart';
import 'package:ken_messenger/nav.dart';

List<int> _samples(Uint8List wav) {
  final data = ByteData.sublistView(wav);
  return [
    for (var i = 44; i + 1 < wav.length; i += 2)
      data.getInt16(i, Endian.little),
  ];
}

double _rms(List<int> s) =>
    math.sqrt(s.fold<double>(0, (a, v) => a + v * v) / s.length) / 32767;

void main() {
  test('son tok 15%: 90ms, pik fèb, desann eksponansyèl, ~850Hz', () {
    final wav = CallToneSynthesizer.buildSendPopWav();
    final s = _samples(wav);
    // 90 ms a 22050 Hz.
    expect(s.length, closeTo(22050 * 0.09, 2));
    // Pik sentetizè a 0,12; ak volim player a 0,55 sa bay
    // 0,066, menm jan ak fichye referans la (pik 0,065).
    final peak = s.map((v) => v.abs()).reduce(math.max) / 32767;
    expect(peak, inInclusiveRange(0.10, 0.13));
    expect(peak * 0.55, closeTo(0.065, 0.01));
    // Frape klè epi desann dous: RMS kòmansman >> RMS fen an.
    final head = s.sublist(0, 220); // ~10 ms
    final tail = s.sublist(s.length - 660); // dènye ~30 ms
    expect(_rms(head), greaterThan(_rms(tail) * 4));
    // Yon sèl nòt ~850 Hz: ~85 pasaj zewo nan 50 ms.
    final first50 = s.sublist(0, 1102);
    var crossings = 0;
    for (var i = 1; i < first50.length; i++) {
      if ((first50[i - 1] < 0) != (first50[i] < 0)) crossings++;
    }
    expect(crossings, inInclusiveRange(78, 92));
  });

  test('menu reyaksyon chat + salon: isScrollControlled + limit 85%', () {
    for (final path in ['lib/chat_page.dart', 'lib/salon_text_page.dart']) {
      final src = File(path).readAsStringSync();
      final start = src.indexOf('void _showMessageActions');
      expect(start, greaterThanOrEqualTo(0), reason: path);
      final block = src.substring(start, start + 900);
      expect(block, contains('isScrollControlled: true'), reason: path);
      expect(block, contains('height * 0.85'), reason: path);
      expect(block, contains('SingleChildScrollView'), reason: path);
    }
  });

  Future<void> openMenu(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => safeShowModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.85,
                  ),
                  backgroundColor: Colors.transparent,
                  builder: (sheetContext) => SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(height: 58, child: Text('❤️😂😮')),
                            const SizedBox(height: 12),
                            for (final label in [
                              'Répondre',
                              'Transférer',
                              'Enregistrer',
                              'Modifier',
                              'Sélectionner',
                              'Supprimer pour moi',
                              'Supprimer pour tout le monde',
                            ])
                              SizedBox(height: 58, child: Text(label)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                child: const Text('ouvri'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ouvri'));
    await tester.pumpAndSettle();
  }

  testWidgets('menu a anndan ekran 360x640: tout opsyon vizib',
      (tester) async {
    await openMenu(tester, const Size(360, 640));
    for (final label in ['Répondre', 'Sélectionner', 'Supprimer pour moi']) {
      final rect = tester.getRect(find.text(label));
      expect(rect.top, greaterThanOrEqualTo(0), reason: label);
      expect(rect.bottom, lessThanOrEqualTo(640), reason: label);
    }
    final emoji = tester.getRect(find.text('❤️😂😮'));
    expect(emoji.top, greaterThanOrEqualTo(0));
  });

  testWidgets('menu a sou ti ekran 320x480: scroll rive anba nèt',
      (tester) async {
    await openMenu(tester, const Size(320, 480));
    // Anlè a anndan ekran an, pa koupe.
    expect(tester.getRect(find.text('❤️😂😮')).top,
        greaterThanOrEqualTo(0));
    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -300));
    await tester.pumpAndSettle();
    final last = tester.getRect(find.text('Supprimer pour tout le monde'));
    expect(last.bottom, lessThanOrEqualTo(480));
    expect(last.top, greaterThanOrEqualTo(0));
  });
}
