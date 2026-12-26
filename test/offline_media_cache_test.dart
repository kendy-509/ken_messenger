import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/offline_media_cache.dart';

void main() {
  late Directory dir;
  late OfflineMediaCache cache;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('offline_media_test');
    cache = OfflineMediaCache.instance..overrideDirectory = dir;
  });

  tearDown(() async {
    cache.overrideDirectory = null;
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('vokal pa mwen: user_id + message_id, jwe offline', () async {
    final saved = await cache.putBytes('user1', 'voice', 'msg1', [1, 2, 3],
        extension: 'm4a');
    expect(saved, isNotNull);
    final hit =
        await cache.cachedFile('user1', 'voice', 'msg1', extension: 'm4a');
    expect(hit, isNotNull);
    expect(await hit!.readAsBytes(), [1, 2, 3]);
    // Lòt kont pa wè kach la.
    expect(
        await cache.cachedFile('user2', 'voice', 'msg1', extension: 'm4a'),
        isNull);
  });

  test('videyo LRU: pi ansyen yo efase an premye', () async {
    for (var i = 0; i < 3; i++) {
      final f = await cache.putBytes(
          'user1', 'video', 'v$i', List.filled(100, i),
          extension: 'mp4');
      await f!.setLastModified(DateTime(2026, 1, 1 + i));
    }
    await cache.pruneVideos('user1', maxBytes: 150);
    expect(await cache.cachedFile('user1', 'video', 'v0', extension: 'mp4'),
        isNull);
    expect(await cache.cachedFile('user1', 'video', 'v2', extension: 'mp4'),
        isNotNull);
  });

  test('dekoneksyon efase tout kach kont lan', () async {
    await cache.putBytes('user1', 'voice', 'm1', [9], extension: 'm4a');
    await cache.putBytes('user1', 'video', 'v1', [9], extension: 'mp4');
    await cache.clearUser('user1');
    expect(await cache.cachedFile('user1', 'voice', 'm1', extension: 'm4a'),
        isNull);
    expect(await cache.cachedFile('user1', 'video', 'v1', extension: 'mp4'),
        isNull);
  });

  test('mesaj koneksyon videyo a klè', () {
    expect(OfflineMediaCache.videoNeedsConnectionMessage,
        contains('Koneksyon nesesè'));
    expect(OfflineMediaCache.maxVideoBytes, 250 * 1024 * 1024);
  });
}
