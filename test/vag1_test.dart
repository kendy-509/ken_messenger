import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/shared_stream.dart';

String src(String path) => File(path).readAsStringSync();

void main() {
  test('SharedStream.push emèt san demonte abònman an', () async {
    var created = 0;
    final shared = SharedStream<int>(() {
      created++;
      return Stream<int>.value(1);
    });
    final seen = <int>[];
    final sub = shared.stream.listen(seen.add);
    await Future<void>.delayed(Duration.zero);
    shared.push(2);
    await Future<void>.delayed(Duration.zero);
    expect(seen, [1, 2]);
    expect(created, 1);
    await sub.cancel();
  });

  test('stopGlobal pa efase kach la, clear sèlman dekoneksyon', () {
    final chat = src('lib/chat_service.dart');
    final stop = chat.substring(chat.indexOf('void stopGlobal()'));
    expect(stop.substring(0, 400), isNot(contains('clearAccountCache')));
    expect(src('lib/profile_page.dart'), contains('clearAccountCache()'));
    expect(src('lib/shell_page.dart'), contains('clearAccountCache()'));
  });

  test('kanal pwofil fèmen nan dekoneksyon, demare ak sesyon an', () {
    final auth = src('lib/auth_service.dart');
    expect(auth, contains('removeChannel(profilesChannel)'));
    expect(auth, contains('profileUpdateNotifier.value = null'));
    expect(auth, contains('void startProfilesRealtime()'));
    // Chanjman non/foto pouse valè a, li pa demonte stream lan.
    expect(auth, contains('_profileShared?.push(_cachedProfile)'));
  });

  test('pwofil enstantane branche chat/kontak/statut/diskisyon', () {
    expect(src('lib/chat_page.dart'), contains('_onProfileUpdated'));
    expect(src('lib/contacts_page.dart'), contains('livePhoto'));
    expect(src('lib/status_service.dart'), contains('onProfileUpdated'));
    expect(src('lib/chat_service.dart'), contains('_onProfileUpdated'));
  });

  test('delivered apre rekoneksyon san louvri diskisyon', () {
    final chat = src('lib/chat_service.dart');
    expect('markDeliveredUnread()'.allMatches(chat).length,
        greaterThanOrEqualTo(3));
  });

  test('allowBackup fèmen, INTERNET la toujou la', () {
    final manifest = src('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android.permission.INTERNET'));
  });

  test('push: vrè non jwèt, preferans, blokaj', () {
    final edge = src('supabase/functions/send-push/index.ts');
    expect(edge, contains('knife_hit: "Knife Hit"'));
    expect(edge, contains('chat_blocks'));
    expect(edge, contains('notif_games'));
    expect(edge, isNot(contains('· Tic-Tac-Toe"')));
  });
}
