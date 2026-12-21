import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/update_service.dart';

UpdateInfo _info() => UpdateInfo(
      latestBuild: kCurrentBuild + 1,
      latestVersion: '9.9.9',
      downloadUrl: 'https://example.com/KenMessenger.apk',
      releasedAt: DateTime.now().toUtc(),
    );

/// Monte UpdateGate la EGZAKTEMAN jan main.dart monte l la:
/// nan `builder` MaterialApp la, anlè Navigator a. Se pozisyon
/// sa a ki te anpeche dialog la parèt (kontèks anlè Navigator).
Widget _app({
  required GlobalKey<NavigatorState> navKey,
  required Future<UpdateInfo?> Function() check,
  Duration interval = const Duration(minutes: 5),
  Stream<UpdateDownloadEvent> Function(UpdateInfo info)? download,
  Future<String> Function(String path)? install,
  Future<bool> Function()? canInstall,
}) {
  return MaterialApp(
    navigatorKey: navKey,
    builder: (context, child) => UpdateGate(
      navigatorKey: navKey,
      checkOverride: check,
      downloadOverride: download,
      installOverride: install,
      canInstallOverride: canInstall,
      checkInterval: interval,
      enableRealtime: false,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const Scaffold(body: Center(child: Text('Akèy'))),
  );
}

void main() {
  setUp(() {
    UpdateService.instance.resetDownloadForTest();
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(1080, 2400);
    view.devicePixelRatio = 1.0;
  });
  testWidgets(
      'dialog mise à jour parèt depi pozisyon builder a (anlè Navigator)',
      (tester) async {
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(_app(navKey: navKey, check: () async => _info()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('v9.9.9'), findsOneWidget);
    expect(find.byType(Dialog), findsOneWidget);
  });

  testWidgets('echèk tchek la pa bloke sesyon an: re-esè peryodik la montre l',
      (tester) async {
    final navKey = GlobalKey<NavigatorState>();
    var calls = 0;
    await tester.pumpWidget(_app(
      navKey: navKey,
      interval: const Duration(seconds: 1),
      check: () async {
        calls++;
        if (calls == 1) throw StateError('rezo fèb');
        return _info();
      },
    ));
    await tester.pump();
    expect(find.byType(Dialog), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('v9.9.9'), findsOneWidget);
  });

  testWidgets('« Plus tard » fèmen l, li pa reparèt nan menm sesyon an',
      (tester) async {
    final navKey = GlobalKey<NavigatorState>();
    var calls = 0;
    await tester.pumpWidget(_app(
      navKey: navKey,
      interval: const Duration(seconds: 1),
      check: () async {
        calls++;
        return _info();
      },
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Dialog), findsOneWidget);
    await tester.ensureVisible(find.text('Plus tard'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Plus tard'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Dialog), findsNothing);
    final callsAfterClose = calls;
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Dialog), findsNothing);
    expect(calls, callsAfterClose);
  });

  testWidgets('telechajman anndan: pousantaj + MB anime, enstalasyon apre 100%',
      (tester) async {
    final navKey = GlobalKey<NavigatorState>();
    final controller = StreamController<UpdateDownloadEvent>();
    String? installedPath;
    await tester.pumpWidget(_app(
      navKey: navKey,
      check: () async => _info(),
      download: (_) => controller.stream,
      install: (path) async {
        installedPath = path;
        return 'ok';
      },
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    controller.add(const UpdateDownloadEvent(
      receivedBytes: 10 * 1024 * 1024,
      totalBytes: 40 * 1024 * 1024,
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('25%'), findsOneWidget);
    expect(find.textContaining('10.0 / 40.0 MB'), findsOneWidget);
    controller.add(const UpdateDownloadEvent(
      receivedBytes: 40 * 1024 * 1024,
      totalBytes: 40 * 1024 * 1024,
      filePath: '/tmp/KenMessenger-update.apk',
    ));
    await tester.pump(const Duration(milliseconds: 600));
    expect(installedPath, '/tmp/KenMessenger-update.apk');
    await controller.close();
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets(
      'echèk enstalasyon: mesaj enstalasyon an, peze ankò RE-TELECHAJE',
      (tester) async {
    final navKey = GlobalKey<NavigatorState>();
    var downloads = 0;
    var installs = 0;
    await tester.pumpWidget(_app(
      navKey: navKey,
      check: () async => _info(),
      download: (_) {
        downloads++;
        return Stream.value(const UpdateDownloadEvent(
          receivedBytes: 40 * 1024 * 1024,
          totalBytes: 40 * 1024 * 1024,
          filePath: '/tmp/KenMessenger-update.apk',
        ));
      },
      install: (path) async {
        installs++;
        return installs == 1 ? 'error' : 'ok';
      },
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byType(FilledButton));
    await tester.pump(const Duration(milliseconds: 600));
    // Mesaj la di se enstalasyon an ki echwe, pa lyen an.
    expect(
      find.textContaining("L'installation a échoué"),
      findsOneWidget,
    );
    expect(find.textContaining('invalide'), findsNothing);
    expect(downloads, 1);
    // Dezyèm peze a re-telechaje (pa re-eseye fichye mouri a),
    // enstalasyon an pase.
    await tester.tap(find.byType(FilledButton));
    await tester.pump(const Duration(milliseconds: 600));
    expect(downloads, 2);
    expect(installs, 2);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets(
      'retou depi paramèt otorizasyon an: enstalasyon an pati pou kont li',
      (tester) async {
    final navKey = GlobalKey<NavigatorState>();
    var installs = 0;
    await tester.pumpWidget(_app(
      navKey: navKey,
      check: () async => _info(),
      download: (_) => Stream.value(const UpdateDownloadEvent(
        receivedBytes: 40 * 1024 * 1024,
        totalBytes: 40 * 1024 * 1024,
        filePath: '/tmp/KenMessenger-update.apk',
      )),
      install: (path) async {
        installs++;
        return installs == 1 ? 'permission' : 'ok';
      },
      canInstall: () async => true,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byType(FilledButton));
    await tester.pump(const Duration(milliseconds: 600));
    expect(installs, 1);
    // Moun lan retounen depi paramèt yo apre otorizasyon an.
    tester.binding.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(installs, 2);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets(
      'background: soti nan dialog la pa kanpe telechajman an, '
      'fini = dialog reparèt + enstalasyon otomatik',
      (tester) async {
    final navKey = GlobalKey<NavigatorState>();
    final controller = StreamController<UpdateDownloadEvent>();
    var installs = 0;
    await tester.pumpWidget(_app(
      navKey: navKey,
      check: () async => _info(),
      download: (_) => controller.stream,
      install: (path) async {
        installs++;
        return 'ok';
      },
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    controller.add(const UpdateDownloadEvent(
      receivedBytes: 10 * 1024 * 1024,
      totalBytes: 40 * 1024 * 1024,
    ));
    await tester.pump(const Duration(milliseconds: 300));
    // Moun lan soti nan dialog la pandan telechajman an.
    await tester.ensureVisible(find.text('Plus tard'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Plus tard'), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(Dialog), findsNothing);
    // Telechajman background la fini: dialog la reparèt epi
    // enstalasyon an pati pou kont li.
    controller.add(const UpdateDownloadEvent(
      receivedBytes: 40 * 1024 * 1024,
      totalBytes: 40 * 1024 * 1024,
      filePath: '/tmp/KenMessenger-update.apk',
    ));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byType(Dialog), findsOneWidget);
    expect(installs, 1);
    await controller.close();
    await tester.pump(const Duration(seconds: 2));
  });
}
