import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/offline_cache.dart';

void main() {
  test('vag2 kach dekoupe: 3 fichye, saveMerged manyen sèlman pa l la',
      () async {
    final dir = await Directory.systemTemp.createTemp('km_vag2');
    addTearDown(() => dir.delete(recursive: true));
    OfflineCache.instance.overrideDirectory = dir;
    addTearDown(() => OfflineCache.instance.overrideDirectory = null);

    await OfflineCache.instance.save('u1', {
      'owner': 'u1',
      'my_profile': {'id': 'u1'},
      'summaries': [1],
      'status_items': [2],
    });
    final names = dir.listSync().map((e) => e.path.split('/').last).toSet();
    expect(names, contains('ken_messenger_cache_u1.json'));
    expect(names, contains('ken_messenger_cache_u1_chat.json'));
    expect(names, contains('ken_messenger_cache_u1_status.json'));

    final chatBefore =
        await File('${dir.path}/ken_messenger_cache_u1_chat.json')
            .readAsString();
    await OfflineCache.instance.saveMerged('u1', {
      'status_items': [3],
    });
    final chatAfter =
        await File('${dir.path}/ken_messenger_cache_u1_chat.json')
            .readAsString();
    expect(chatAfter, chatBefore,
        reason: 'yon chanjman statut pa re-ekri fichye chat la');

    final loaded = await OfflineCache.instance.load('u1');
    expect(loaded?['status_items'], [3]);
    expect(loaded?['summaries'], [1]);
    expect((loaded?['my_profile'] as Map)['id'], 'u1');
  });

  test('vag2 migrasyon: ansyen kach monolitik li san pèdi anyen', () async {
    final dir = await Directory.systemTemp.createTemp('km_vag2_mig');
    addTearDown(() => dir.delete(recursive: true));
    OfflineCache.instance.overrideDirectory = dir;
    addTearDown(() => OfflineCache.instance.overrideDirectory = null);

    // Ansyen fòma: tout kle nan yon sèl fichye.
    await File('${dir.path}/ken_messenger_cache_u2.json').writeAsString(
      jsonEncode({
        'owner': 'u2',
        'my_profile': {'id': 'u2'},
        'pending': [
          {'id': 'm1'}
        ],
        'status_seen': ['s1'],
      }),
    );
    final loaded = await OfflineCache.instance.load('u2');
    expect((loaded?['pending'] as List).length, 1);
    expect(loaded?['status_seen'], ['s1']);

    // Premye ekriti a separe l; done yo rete.
    await OfflineCache.instance.saveMerged('u2', {'pending': []});
    final reloaded = await OfflineCache.instance.load('u2');
    expect(reloaded?['pending'], isEmpty);
    expect(reloaded?['status_seen'], ['s1']);
    expect((reloaded?['my_profile'] as Map)['id'], 'u2');
  });

  test('vag2 videyo san RAM + demaraj san tann (sous verifye)', () {
    final chatPage = File('lib/chat_page.dart').readAsStringSync();
    expect(chatPage, contains('sendVideoFile'));
    expect(chatPage, isNot(contains('sendVideo(\n                convId,')));
    final chatService = File('lib/chat_service.dart').readAsStringSync();
    expect(chatService, contains('_uploadMediaFile'));
    expect(chatService, contains('final at = DateTime.now();'));
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('unawaited(() async {'));
    final status = File('lib/status_service.dart').readAsStringSync();
    expect(status, contains('_pendingSeenIds'));
    expect(status, contains('expiryTimer'));
    expect(status, isNot(contains('Timer(const Duration(seconds: 5), () {\n        if (_cacheOwnerId == uid) unawaited(markSeen')));
  });
}
