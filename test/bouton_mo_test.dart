import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/nav.dart';

/// Kendy: siprime kontak, li pa siprime vre; analize bouton mò yo.
/// 1) Yon fèy ki fèmen epi louvri yon lòt fèy menm etikèt la
///    touswit te vale an silans pa gad anti-doub la.
/// 2) deleteContact/saveContact pa t pouse lis la bay ekran yo
///    ni kach offline lan: kontak la te rete parèt/reparèt.
void main() {
  testWidgets('fèy -> fèy menm etikèt: dezyèm lan louvri, pa mò',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => safeShowModalBottomSheet<void>(
                  context: context,
                  builder: (sheetContext) => SizedBox(
                    height: 200,
                    child: Center(
                      child: FilledButton(
                        onPressed: () {
                          if (!safePop(sheetContext)) return;
                          safeShowModalBottomSheet<void>(
                            context: context,
                            builder: (_) => const SizedBox(
                              height: 200,
                              child: Center(child: Text('Dezyèm fèy')),
                            ),
                          );
                        },
                        child: const Text('Aksyon'),
                      ),
                    ),
                  ),
                ),
                child: const Text('Louvri'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Louvri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aksyon'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('Dezyèm fèy'), findsOneWidget);
  });

  testWidgets('doub peze menm fèy la pa anpile 2 fèy', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () {
                  opened++;
                  safeShowModalBottomSheet<void>(
                    context: context,
                    builder: (_) => const SizedBox(
                      height: 200,
                      child: Center(child: Text('Fèy')),
                    ),
                  );
                },
                child: const Text('Louvri'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Louvri'));
    await tester.tap(find.text('Louvri'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(opened, greaterThanOrEqualTo(1));
    expect(find.text('Fèy'), findsOneWidget);
  });

  test('deleteContact ak saveContact emèt lis la + kach offline', () {
    final source = File('lib/auth_service.dart').readAsStringSync();
    expect(source, contains('void _emitCachedContacts'));
    expect(source, contains('_contactsController.add'));
    expect(source, contains("saveMerged(uid, {'contacts': contacts})"));
    final delStart = source.indexOf('Future<void> deleteContact');
    final delBlock = source.substring(delStart, delStart + 2600);
    expect(delBlock, contains('_emitCachedContacts(user.id)'));
    final saveStart = source.indexOf('Future<void> saveContact');
    final saveBlock = source.substring(saveStart, saveStart + 3200);
    expect(saveBlock, contains('_emitCachedContacts(user.id)'));
  });

  test('okenn bouton mò vid nan lib la', () {
    final dead = RegExp(r'on(Pressed|Tap|LongPress):\s*(\(\)\s*\{\s*\}|null)');
    for (final f in Directory('lib').listSync().whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      expect(dead.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
    }
  });
}
