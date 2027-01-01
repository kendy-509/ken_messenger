import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/update_service.dart';

UpdateInfo _info() => UpdateInfo(
      latestBuild: kCurrentBuild + 1,
      latestVersion: '1.1.0',
      downloadUrl:
          'https://github.com/kendy-509/ken_messenger/releases/latest/download/KenMessenger.apk',
      releasedAt: DateTime.now().toUtc(),
    );

Widget _app({
  required GlobalKey<NavigatorState> navKey,
  required List<String> abis,
  required void Function(String url) onDownload,
}) {
  return MaterialApp(
    navigatorKey: navKey,
    builder: (context, child) => UpdateGate(
      navigatorKey: navKey,
      checkOverride: () async => _info(),
      abisOverride: () async => abis,
      downloadOverride: (info) {
        onDownload(info.downloadUrl);
        return const Stream<UpdateDownloadEvent>.empty();
      },
      installOverride: (_) async => 'ok',
      canInstallOverride: () async => true,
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

  test('rezolisyon ABI: arm64 telechaje arm64 otomatik', () {
    final primary = resolveUpdateAbi(_info(), ['arm64-v8a', 'armeabi-v7a']);
    expect(primary.downloadUrl, endsWith('/KenMessenger.apk'));
  });

  test('rezolisyon ABI: aparèy arm32 telechaje arm32 otomatik', () {
    final primary = resolveUpdateAbi(_info(), ['armeabi-v7a', 'armeabi']);
    expect(primary.downloadUrl, endsWith('KenMessenger-arm32.apk'));
  });

  test('rezolisyon ABI: enkoni fallback arm64 pwòp, config arm32', () {
    final info = UpdateInfo(
      latestBuild: 99,
      latestVersion: '1.1.0',
      downloadUrl: 'https://example.com/app.apk',
      downloadUrlArm32: 'https://example.com/app32.apk',
      releasedAt: null,
    );
    expect(resolveUpdateAbi(info, const []).downloadUrl,
        'https://example.com/app.apk');
    expect(resolveUpdateAbi(info, ['armeabi-v7a']).downloadUrl,
        'https://example.com/app32.apk');
  });

  testWidgets('aparèy arm32: bouton prensipal la telechaje arm32',
      (tester) async {
    String? url;
    await tester.pumpWidget(_app(
      navKey: GlobalKey<NavigatorState>(),
      abis: ['armeabi-v7a'],
      onDownload: (u) => url = u,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    // Bouton prensipal la + ti lyen 32 bits sekou a anba a.
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.byKey(const ValueKey('update-arm32-link')), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(url, endsWith('KenMessenger-arm32.apk'));
  });

  testWidgets('aparèy arm64: bouton an telechaje arm64 otomatik',
      (tester) async {
    String? url;
    await tester.pumpWidget(_app(
      navKey: GlobalKey<NavigatorState>(),
      abis: ['arm64-v8a', 'armeabi-v7a'],
      onDownload: (u) => url = u,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(FilledButton), findsOneWidget);
    // arm64 konfime: pa gen lyen 32 bits, pa enstale 32 bits.
    expect(find.byKey(const ValueKey('update-arm32-link')), findsNothing);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(url, endsWith('/KenMessenger.apk'));
  });

  testWidgets('preview dyalòg deteksyon otomatik + lyen 32 bits',
      (tester) async {
    await tester.pumpWidget(_app(
      navKey: GlobalKey<NavigatorState>(),
      abis: const [],
      onDownload: (_) {},
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/update-abi-preview.png'),
    );
  });

  testWidgets('ABI enkonu: lyen 32 bits la telechaje arm32 dirèkteman',
      (tester) async {
    String? url;
    await tester.pumpWidget(_app(
      navKey: GlobalKey<NavigatorState>(),
      abis: const [],
      onDownload: (u) => url = u,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final link = find.byKey(const ValueKey('update-arm32-link'));
    expect(link, findsOneWidget);
    expect(find.text('Télécharger la version 32 bits'), findsOneWidget);
    // Lyen an anwo zòn navigasyon an, pa bare, tape l mache.
    final rect = tester.getRect(link);
    expect(rect.bottom, lessThan(2400 - 48));
    await tester.tap(link);
    await tester.pump();
    expect(url, endsWith('KenMessenger-arm32.apk'));
  });

  test('fichye pare arm64 pa sèvi pou lyen 32 bits la', () async {
    final urls = <String>[];
    Stream<UpdateDownloadEvent> fake(UpdateInfo info) async* {
      urls.add(info.downloadUrl);
      yield const UpdateDownloadEvent(
          receivedBytes: 10, totalBytes: 10, filePath: '/tmp/fake.apk');
    }

    final info = _info();
    UpdateService.instance.startDownload(info, override: fake);
    await Future<void>.delayed(Duration.zero);
    expect(
        UpdateService.instance
            .readyFilePathFor(info.latestBuild, info.downloadUrl),
        '/tmp/fake.apk');
    expect(
        UpdateService.instance
            .readyFilePathFor(info.latestBuild, info.arm32Url),
        isNull);
    UpdateService.instance
        .startDownload(info.withUrl(info.arm32Url), override: fake);
    await Future<void>.delayed(Duration.zero);
    expect(urls.last, endsWith('KenMessenger-arm32.apk'));
    expect(
        UpdateService.instance
            .readyFilePathFor(info.latestBuild, info.arm32Url),
        '/tmp/fake.apk');
  });
}
