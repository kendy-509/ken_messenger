import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/nav.dart';

/// Repwodiksyon bug Kendy a (Build #90): peze « Transférer » nan
/// menu mesaj la pa louvri lis kontak Ken Messenger yo.
///
/// Koz: menu mesaj la ak lis transfere a se 2 fèy (bottom sheet)
/// ki louvri depi menm paj la ak menm etikèt gad defò a ('sheet').
/// Lè w peze Transférer, menu an fè pop epi lis la eseye louvri
/// touswit, men gad la toujou kenbe kle a jous animasyon fèmti
/// menu an fini — dezyèm fèy la inyore an silans.
void main() {
  Widget app({required Object? forwardGuardKey}) {
    return MaterialApp(
      home: Builder(
        builder: (pageContext) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => safeShowModalBottomSheet<void>(
                context: pageContext,
                builder: (sheetContext) => ListTile(
                  title: const Text('Transférer'),
                  onTap: () {
                    if (!safePop(sheetContext)) return;
                    // Menm jan ak _forwardMessage nan chat_page.dart.
                    safeShowModalBottomSheet<void>(
                      context: pageContext,
                      guardKey: forwardGuardKey,
                      builder: (_) =>
                          const ListTile(title: Text('Transférer à…')),
                    );
                  },
                ),
              ),
              child: const Text('Menu'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('san guardKey apa, lis la parèt apre re-esè gad la',
      (tester) async {
    await tester.pumpWidget(app(forwardGuardKey: null));
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transférer'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('Transférer à…'), findsOneWidget);
  });

  testWidgets('ak guardKey apa, lis transfere a parèt touswit',
      (tester) async {
    await tester.pumpWidget(app(forwardGuardKey: 'forward-sheet'));
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transférer'));
    await tester.pumpAndSettle();
    expect(find.text('Transférer à…'), findsOneWidget);
  });

  test('_forwardMessage nan chat_page.dart gen guardKey apa pa l', () {
    final source = File('lib/chat_page.dart').readAsStringSync();
    final start = source.indexOf('Future<void> _forwardMessage');
    expect(start, greaterThanOrEqualTo(0));
    final block = source.substring(start, start + 600);
    expect(block, contains("guardKey: 'forward-sheet'"));
  });
}
