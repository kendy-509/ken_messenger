import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/home_badge_logic.dart';
import 'package:ken_messenger/offline_media_cache.dart';
import 'package:ken_messenger/status_service.dart';

/// Pati A: badj Akèy (konvèsasyon poko li), rapèl espas 220 Mo,
/// stats/efase kach pa kategori, medya ekspire 30 jou, statut
/// rekòmanse sou premye poko wè a.
void main() {
  test('badj Akèy: 10 konvèsasyon poko li, 2 li -> 8 (pa total mesaj)', () {
    // 10 konvèsasyon ak mesaj poko li, kantite mesaj yo varye.
    final unread = [3, 1, 5, 2, 1, 4, 1, 2, 7, 1];
    expect(unreadConversationCount(unread), 10);
    // 2 konvèsasyon li: badj la desann a 8, menm si total mesaj
    // poko li yo te plis pase 10.
    unread[0] = 0;
    unread[8] = 0;
    expect(unreadConversationCount(unread), 8);
    expect(unreadConversationCount(const []), 0);
    expect(unreadConversationCount(const [0, 0, 0]), 0);
  });

  test('badj: 0 kache, 99+ maksimòm', () {
    expect(badgeLabel(0), isNull);
    expect(badgeLabel(1), '1');
    expect(badgeLabel(99), '99');
    expect(badgeLabel(100), '99+');
    expect(badgeLabel(250), '99+');
  });

  test('rapèl espas: sèlman a 220 Mo oswa plis', () {
    expect(shouldShowStorageReminder(0), isFalse);
    expect(
      shouldShowStorageReminder(storageReminderThresholdBytes - 1),
      isFalse,
    );
    expect(shouldShowStorageReminder(storageReminderThresholdBytes), isTrue);
    expect(
      shouldShowStorageReminder(storageReminderThresholdBytes * 2),
      isTrue,
    );
  });

  test('fòma gwosè kach la an Mo/Go', () {
    expect(formatCacheSize(0), '0 Mo');
    expect(formatCacheSize(50 * 1024), '0 Mo');
    expect(formatCacheSize(12 * 1024 * 1024), '12,0 Mo');
    expect(formatCacheSize(220 * 1024 * 1024), '220,0 Mo');
    expect(formatCacheSize(1536 * 1024 * 1024), '1,50 Go');
  });

  test('medya ekspire: plis pase 30 jou sèlman', () {
    final now = DateTime(2026, 12, 27, 12);
    expect(
      OfflineMediaCache.isExpiredMedia(
        now.subtract(const Duration(days: 29)),
        now: now,
      ),
      isFalse,
    );
    expect(
      OfflineMediaCache.isExpiredMedia(
        now.subtract(const Duration(days: 30)),
        now: now,
      ),
      isFalse,
    );
    expect(
      OfflineMediaCache.isExpiredMedia(
        now.subtract(const Duration(days: 31)),
        now: now,
      ),
      isTrue,
    );
  });

  group('kach medya: stats + efase pa kategori', () {
    late Directory dir;
    late OfflineMediaCache cache;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('pati_a_cache_test');
      cache = OfflineMediaCache.instance..overrideDirectory = dir;
    });

    tearDown(() async {
      cache.overrideDirectory = null;
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('stats pa kategori, clearKind efase sèlman kategori a', () async {
      await cache.putBytes('user1', 'voice', 'm1', List.filled(100, 1),
          extension: 'm4a');
      await cache.putBytes('user1', 'voice', 'm2', List.filled(50, 2),
          extension: 'm4a');
      await cache.putBytes('user1', 'video', 'v1', List.filled(200, 3),
          extension: 'mp4');
      // Lòt kont lan pa melanje nan stats la.
      await cache.putBytes('user2', 'video', 'v9', List.filled(999, 4),
          extension: 'mp4');

      final stats = await cache.stats('user1');
      expect(stats['voice']!.bytes, 150);
      expect(stats['voice']!.files, 2);
      expect(stats['video']!.bytes, 200);
      expect(stats['video']!.files, 1);

      await cache.clearKind('user1', 'voice');
      final after = await cache.stats('user1');
      expect(after['voice']!.bytes, 0);
      expect(after['voice']!.files, 0);
      // Videyo a rete, kopi lokal sèlman ki efase.
      expect(after['video']!.bytes, 200);
      expect(
        await cache.cachedFile('user1', 'video', 'v1', extension: 'mp4'),
        isNotNull,
      );
      // Lòt kont lan pa touche.
      expect((await cache.stats('user2'))['video']!.bytes, 999);
    });

    test('stats kont san kach = 0, san kreye dosye', () async {
      final stats = await cache.stats('personn');
      expect(stats['voice']!.bytes, 0);
      expect(stats['video']!.bytes, 0);
    });
  });

  test('statut: firstUnseenIndex = premye poko wè a, -1 si tout wè', () {
    StatusItem item(String id, String owner, int minute) => StatusItem(
          id: id,
          ownerId: owner,
          ownerName: owner,
          ownerPhone: '',
          ownerPhotoUrl: null,
          kind: 'text',
          textContent: '',
          textColor: 0,
          bgIndex: 0,
          mediaUrl: null,
          mediaStartMs: 0,
          durationMs: 5000,
          createdAt: DateTime(2026, 12, 27, 10, minute),
          expiresAt: DateTime(2026, 12, 28, 10, minute),
        );
    final groups = groupStatuses(
      [
        item('a1', 'alice', 1),
        item('a2', 'alice', 2),
        item('a3', 'alice', 3),
        item('b1', 'bob', 4),
        item('me1', 'me', 5),
      ],
      {'a1', 'b1'},
      'me',
      now: DateTime(2026, 12, 27, 12),
    );
    final alice = groups.firstWhere((g) => g.ownerId == 'alice');
    expect(alice.hasUnseen, isTrue);
    expect(alice.firstUnseenIndex, 1);
    final bob = groups.firstWhere((g) => g.ownerId == 'bob');
    expect(bob.hasUnseen, isFalse);
    expect(bob.firstUnseenIndex, -1);
    final mine = groups.firstWhere((g) => g.isMine);
    expect(mine.firstUnseenIndex, 0);
  });
}
