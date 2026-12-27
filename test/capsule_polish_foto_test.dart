import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/capsule_service.dart';
import 'package:ken_messenger/capsule_widgets.dart';

void main() {
  testWidgets('foto kat kapsil fèmen + pare', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final now = DateTime(2026, 12, 26, 18, 19);
    Widget card(DateTime unlock, String meta) => CapsuleCard(
          messageId: meta,
          body: CapsulePayload(mode: CapsuleMode.capsule, unlockAt: unlock)
              .encode(),
          isMine: true,
          clock: () => now,
          metaLabel: meta,
          metaTicks: const Icon(Icons.done_all_rounded,
              size: 15, color: Colors.white),
          opener: (_) async =>
              const CapsuleSecret(kind: CapsuleSecretKind.text, body: 'x'),
        );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          backgroundColor: const Color(0xFF0B0E14),
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                card(now.add(const Duration(minutes: 4, seconds: 12)), '6h23'),
                const SizedBox(height: 24),
                card(now.subtract(const Duration(minutes: 1)), '6h23'),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/kapsil-kat-femen-pare.png'));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
