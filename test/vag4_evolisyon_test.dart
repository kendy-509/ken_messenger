import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/vag4_service.dart';
import 'package:ken_messenger/cached_image.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/voice_room_service.dart';

void main() {
  test('antèt Akèy: rechèch/Support sèk blan plat 42, san imaj 3D', () {
    final shell = File('lib/shell_page.dart').readAsStringSync();
    final admin = File('lib/admin_widgets.dart').readAsStringSync();
    expect(shell, contains('Icons.search_rounded'));
    expect(shell, isNot(contains('searchIconBytes')));
    expect(admin, contains('Icons.support_agent_rounded'));
    expect(admin, isNot(contains("t('support')")));
  });
  group('Vag4 B2 efemè', () {
    test('expiresAt 24h/7j, desaktive null', () {
      final now = DateTime(2026, 12, 23, 10);
      expect(
          EphemeralLogic.expiresAtFor(
              createdAt: now, durationSec: EphemeralLogic.daySec),
          now.add(const Duration(days: 1)));
      expect(
          EphemeralLogic.expiresAtFor(
              createdAt: now, durationSec: EphemeralLogic.weekSec),
          now.add(const Duration(days: 7)));
      expect(EphemeralLogic.expiresAtFor(createdAt: now, durationSec: null),
          isNull);
      expect(EphemeralLogic.normalizeDurationSec(123), isNull);
    });
  });
  group('Vag4 B1 vitès', () {
    test('sik 1-1.5-2-1', () {
      expect(VoiceSpeedLogic.next(1), 1.5);
      expect(VoiceSpeedLogic.next(1.5), 2);
      expect(VoiceSpeedLogic.next(2), 1);
    });
  });
  group('Vag4 B4 son', () {
    test('chanèl apa pa son', () {
      final ids = ContactSoundLogic.options.map((o) => o.channelId).toSet();
      expect(ids.length, ContactSoundLogic.options.length);
    });
  });
  group('Vag4 #18 rezo fèb', () {
    test('priyorite tèks/vokal, videyo pa otomatik', () {
      expect(WeakNetworkLogic.priorityRank('text'),
          lessThan(WeakNetworkLogic.priorityRank('video')));
      expect(
          WeakNetworkLogic.shouldAutoDownload(
              kind: "video", weakNetwork: true, sizeBytes: 1000000),
          isFalse);
      expect(
          WeakNetworkLogic.shouldAutoDownload(
              kind: "voice", weakNetwork: true, sizeBytes: 100000),
          isTrue);
    });
  });
  group('Vag4 #14 salon', () {
    test('1-9 zanmi (10 max ak kreyatè a, Pati B Salons)', () {
      expect(VoiceRoomLogic.validFriendCount(0), isFalse);
      expect(VoiceRoomLogic.validFriendCount(1), isTrue);
      expect(VoiceRoomLogic.validFriendCount(9), isTrue);
      expect(VoiceRoomLogic.validFriendCount(10), isFalse);
    });
  });

  group('Vag4 final +14', () {
    test('document san 10 Mo nan etikèt, limit rete nan kòd', () {
      final settings = File('lib/app_settings.dart').readAsStringSync();
      final service = File('lib/chat_service.dart').readAsStringSync();
      expect(settings, contains("'sendDocument': 'Envoyer un document'"));
      expect(settings, isNot(contains('Envoyer un document (10 Mo')));
      expect(service, contains('maxDocumentBytes = 10 * 1024 * 1024'));
    });
    test('menu chat + trajet scroll, pa gen pill streak pèmanan', () {
      final chat = File('lib/chat_page.dart').readAsStringSync();
      final vag3 = File('lib/vag3_widgets.dart').readAsStringSync();
      expect(chat, contains("guardKey: 'chat-settings'"));
      expect(chat, contains('isScrollControlled: true'));
      expect(chat, contains('SingleChildScrollView'));
      expect(vag3, contains('SingleChildScrollView'));
      // +16: pill 🔥 pèmanan an retire; selebrasyon 3 jou sèlman.
      expect(chat, isNot(contains('StreakBadge(')));
      expect(chat, contains('_maybeCelebrateStreak3'));
    });
    test('offline: RPC rezo pa lanse fallback, kach rete', () {
      final service = File('lib/chat_service.dart').readAsStringSync();
      expect(service, contains('if (isNetworkError(e)) rethrow;'));
      expect(service, contains('CachedImageCache.cachedFile'));
    });
    test('imaj kach disk parèt san rezo', () async {
      final dir = await Directory.systemTemp.createTemp('ken-cache-test');
      addTearDown(() async {
        CachedImageCache.resetForTest();
        CachedImageCache.overrideDirectory = null;
        await dir.delete(recursive: true);
      });
      CachedImageCache.resetForTest();
      CachedImageCache.overrideDirectory = dir;
      const url = 'r2://avatar/u1/photo.jpg?v=2';
      final cacheDir = Directory('${dir.path}/ken_image_cache');
      await cacheDir.create(recursive: true);
      final stable =
          File('${cacheDir.path}/${CachedImageCache.stableFileNameFor(url)}');
      await stable.writeAsBytes([1, 2, 3]);
      expect(await CachedImageCache.cachedFile(url), isNotNull);
      expect(CachedImageCache.knownFile(url)?.path, stable.path);
    });
    test('repons vid pa efase kach la premye fwa', () {
      expect(
          shouldAcceptEmptySummaries(
              cacheCount: 3, serverCount: 0, consecutiveEmpty: 0),
          isFalse);
      expect(
          shouldAcceptEmptySummaries(
              cacheCount: 3, serverCount: 0, consecutiveEmpty: 1),
          isTrue);
      expect(
          shouldAcceptEmptySummaries(
              cacheCount: 0, serverCount: 0, consecutiveEmpty: 0),
          isTrue);
    });
  });
}
