import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/push_service.dart';

void main() {
  test('chanèl apèl la se nouvo chanèl ringtone la', () {
    expect(PushService.callsChannelId, 'ken_calls_v2');
    expect(PushService.ringtoneUri, 'content://settings/system/ringtone');
  });

  test('manifest la gen full-screen intent pou apèl entrant', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android.permission.USE_FULL_SCREEN_INTENT'));
    expect(manifest, contains('android.permission.INTERNET'));
  });

  test('send-push: apèl la data-only, pa son mesaj par defo', () {
    final fn =
        File('supabase/functions/send-push/index.ts').readAsStringSync();
    expect(fn, contains('ken_calls_v2'));
    expect(fn, contains('data.title = title'));
  });
}
