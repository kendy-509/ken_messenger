import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('badj ikon an soti lè antre nan APK a ak lè klike notifikasyon an',
      () {
    final push = File('lib/push_service.dart').readAsStringSync();
    final shell = File('lib/shell_page.dart').readAsStringSync();
    // Sèlman chan mesaj la efase: notifikasyon apèl la pa manyen.
    expect(push, contains('clearMessageNotifications'));
    expect(push, contains('n.channelId == messagesChannelId'));
    expect(push, isNot(contains('cancelAll')));
    // Antre nan APK a (init) + klike sou notifikasyon an (tap).
    expect(
      'unawaited(clearMessageNotifications());'.allMatches(push).length,
      greaterThanOrEqualTo(2),
    );
    // Retounen nan APK a (resumed).
    expect(
      shell,
      contains('PushService.instance.clearMessageNotifications();'),
    );
  });
}
