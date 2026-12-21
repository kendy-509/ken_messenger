import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/status_page.dart';
import 'package:ken_messenger/status_service.dart';
import 'package:ken_messenger/video_compress_service.dart';

/// Kendy 2026-12-21: 1) videyo statut 14 s + diskisyon 15 s
/// konprese sou telefòn lan anvan upload (koupe vrèman, redui,
/// kalite rete bèl, pwoteje sèvè a). 2) Poste statut: moun lan
/// ka soti, statut la ale an background VIZIB, klike sou sèk
/// la li wè « en cours » anlè, li ale nòmal.
void main() {
  group('desizyon konpresyon an', () {
    test('trim toujou konprese, menm ti fichye', () {
      expect(
        KenVideoCompressor.needsCompression(
          fileBytes: 500 * 1024,
          startMs: 30000,
          sourceDurationMs: 120000,
          segmentMs: 14000,
        ),
        isTrue,
      );
    });

    test('sous pi long pase segman an konprese (koupe vrèman)', () {
      expect(
        KenVideoCompressor.needsCompression(
          fileBytes: 20 * 1024 * 1024,
          startMs: 0,
          sourceDurationMs: 120000,
          segmentMs: 15000,
        ),
        isTrue,
      );
    });

    test('videyo kout deja lejè pa konprese, kalite a rete', () {
      expect(
        KenVideoCompressor.needsCompression(
          fileBytes: 2 * 1024 * 1024,
          startMs: 0,
          sourceDurationMs: 10000,
          segmentMs: 14000,
        ),
        isFalse,
      );
    });

    test('videyo kout men lou konprese', () {
      expect(
        KenVideoCompressor.needsCompression(
          fileBytes: 20 * 1024 * 1024,
          startMs: 0,
          sourceDurationMs: 14000,
          segmentMs: 14000,
        ),
        isTrue,
      );
    });

    test('estimasyon: 14 s ak 15 s nan zòn 2-3 MB', () {
      final mb14 = KenVideoCompressor.estimateBytes(14000) / (1024 * 1024);
      final mb15 = KenVideoCompressor.estimateBytes(15000) / (1024 * 1024);
      expect(mb14, greaterThan(2.0));
      expect(mb14, lessThan(3.2));
      expect(mb15, greaterThan(2.0));
      expect(mb15, lessThan(3.2));
    });
  });

  group('compressTrim', () {
    late Directory dir;
    late File source;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('km_video_test');
      source = File('${dir.path}/source.mp4');
      await source.writeAsBytes(List<int>.filled(20 * 1024 * 1024, 7));
    });

    tearDown(() async {
      KenVideoCompressor.overrideForTest = null;
      await dir.delete(recursive: true);
    });

    test('siksè: nouvo fichye, startMs 0, pwogrè rapòte', () async {
      var seenStart = -1;
      var seenSegment = -1;
      KenVideoCompressor.overrideForTest = ({
        required sourcePath,
        required outputPath,
        required startMs,
        required segmentMs,
        onProgress,
      }) async {
        seenStart = startMs;
        seenSegment = segmentMs;
        onProgress?.call(0.5);
        onProgress?.call(1.0);
        await File(outputPath)
            .writeAsBytes(List<int>.filled(2 * 1024 * 1024, 1));
        return outputPath;
      };
      final progresses = <double>[];
      final result = await KenVideoCompressor.compressTrim(
        sourcePath: source.path,
        outputPath: '${dir.path}/out.cmp.mp4',
        startMs: 45000,
        segmentMs: 14000,
        sourceDurationMs: 120000,
        onProgress: progresses.add,
      );
      expect(result.compressed, isTrue);
      expect(result.startMs, 0);
      expect(result.path, endsWith('out.cmp.mp4'));
      expect(seenStart, 45000);
      expect(seenSegment, 14000);
      expect(progresses, [0.5, 1.0]);
    });

    test('echèk: re-esè yon fwa, apre orijinal la ak trim metadone',
        () async {
      var attempts = 0;
      KenVideoCompressor.overrideForTest = ({
        required sourcePath,
        required outputPath,
        required startMs,
        required segmentMs,
        onProgress,
      }) async {
        attempts++;
        throw StateError('encoder busy');
      };
      final result = await KenVideoCompressor.compressTrim(
        sourcePath: source.path,
        outputPath: '${dir.path}/out.cmp.mp4',
        startMs: 45000,
        segmentMs: 15000,
        sourceDurationMs: 120000,
      );
      expect(attempts, 2);
      expect(result.compressed, isFalse);
      expect(result.path, source.path);
      expect(result.startMs, 45000);
    });

    test('deja lejè san trim: motè a pa rele ditou', () async {
      final light = File('${dir.path}/light.mp4');
      await light.writeAsBytes(List<int>.filled(1024 * 1024, 3));
      var called = false;
      KenVideoCompressor.overrideForTest = ({
        required sourcePath,
        required outputPath,
        required startMs,
        required segmentMs,
        onProgress,
      }) async {
        called = true;
        return outputPath;
      };
      final result = await KenVideoCompressor.compressTrim(
        sourcePath: light.path,
        outputPath: '${dir.path}/out.cmp.mp4',
        startMs: 0,
        segmentMs: 14000,
        sourceDurationMs: 9000,
      );
      expect(called, isFalse);
      expect(result.path, light.path);
    });
  });

  test('PendingStatus: JSON ale-retou san pèdi anyen', () {
    final job = PendingStatus(
      id: '123-456',
      ownerId: 'user-1',
      kind: 'video',
      caption: 'Bonjou',
      localPath: '/tmp/pending_status/123.mp4',
      extension: 'mp4',
      startMs: 30000,
      durationMs: 14000,
      sourceDurationMs: 90000,
    );
    final back = PendingStatus.fromJson(job.toJson());
    expect(back.id, job.id);
    expect(back.kind, 'video');
    expect(back.caption, 'Bonjou');
    expect(back.startMs, 30000);
    expect(back.sourceDurationMs, 90000);
    expect(back.phase, PendingStatusPhase.queued);
  });

  testWidgets('ekran en cours: banyè anlè, pwogrè, pousantaj',
      (tester) async {
    final job = PendingStatus(
      id: 'job-1',
      ownerId: 'user-1',
      kind: 'video',
      caption: 'Statut mwen',
      localPath: '/tmp/x.mp4',
      extension: 'mp4',
      durationMs: 14000,
      phase: PendingStatusPhase.compressing,
      progress: 0.42,
    );
    StatusService.instance.pendingNotifier.value = [job];
    addTearDown(
      () => StatusService.instance.pendingNotifier.value = const [],
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: PendingStatusPage(dark: false, group: null, groups: []),
      ),
    );
    await tester.pump();
    // Banyè « en cours » la anlè ekran an (lang defò fransè).
    expect(find.text('Publication en cours…'), findsOneWidget);
    expect(find.text('42 %'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('Statut mwen'), findsOneWidget);
    // Banyè a anlè aperçu a.
    final bannerY = tester.getTopLeft(find.text('Publication en cours…')).dy;
    final captionY = tester.getTopLeft(find.text('Statut mwen')).dy;
    expect(bannerY, lessThan(captionY));
  });

  testWidgets('ekran en cours echwe: erè vizib, Réessayer + Supprimer',
      (tester) async {
    final job = PendingStatus(
      id: 'job-2',
      ownerId: 'user-1',
      kind: 'photo',
      caption: '',
      localPath: '/tmp/x.jpg',
      extension: 'jpg',
      phase: PendingStatusPhase.failed,
    );
    StatusService.instance.pendingNotifier.value = [job];
    addTearDown(
      () => StatusService.instance.pendingNotifier.value = const [],
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: PendingStatusPage(dark: false, group: null, groups: []),
      ),
    );
    await tester.pump();
    expect(find.text('La publication a échoué'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    expect(find.text('Supprimer le statut'), findsOneWidget);
  });

  test('kòd la: konpresyon nan 2 chemen yo, background vizib la', () {
    final statusService = File('lib/status_service.dart').readAsStringSync();
    final statusPage = File('lib/status_page.dart').readAsStringSync();
    final chatService = File('lib/chat_service.dart').readAsStringSync();
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final gradle = File('android/gradle.properties').readAsStringSync();

    // Pakè Media3 a + pwopriyete compileSdk 36 la.
    expect(pubspec, contains('video_compress_next'));
    expect(gradle, contains('videoCompressNextMedia3Version=1.11.1'));

    // Statut: file background, konpresyon 14 s, sove sou disk.
    expect(statusService, contains('enqueueVideo'));
    expect(statusService, contains('segmentMs: 14000'));
    expect(statusService, contains("'status_pending'"));
    expect(statusService, contains('pendingNotifier'));

    // Diskisyon: konpresyon 15 s anvan upload nan file a.
    expect(chatService, contains('segmentMs: 15000'));
    expect(chatService, contains('KenVideoCompressor.compressTrim'));

    // Paj yo: anfile epi soti touswit; sèk la montre en cours.
    expect(statusPage, contains('enqueueText'));
    expect(statusPage, contains('enqueuePhoto'));
    expect(statusPage, contains('enqueueVideo'));
    expect(statusPage, contains('enqueueVoice'));
    expect(statusPage, contains('PendingStatusPage'));
    expect(statusPage, contains("t('statusPublishingShort')"));
    expect(statusPage, isNot(contains('publishVideoFile(')));
  });
}
