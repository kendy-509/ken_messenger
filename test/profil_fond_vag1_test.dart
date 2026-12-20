import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/offline_cache.dart';

void main() {
  test(
      'dekoneksyon/strip: pwofil + fond admin yo rete, mesaj yo ale '
      '(offline pa gen K ni fond defò)', () async {
    final dir = await Directory.systemTemp.createTemp('km_vag1_test');
    addTearDown(() => dir.delete(recursive: true));
    OfflineCache.instance.overrideDirectory = dir;
    addTearDown(() => OfflineCache.instance.overrideDirectory = null);

    await OfflineCache.instance.save('user-1', {
      'owner': 'user-1',
      'my_profile': {
        'id': 'user-1',
        'display_name': 'Kendy',
        'phone': '+50900000000',
        'photo_url': 'https://example.com/avatar.jpg?v=1',
      },
      'app_backgrounds': {
        'home': 'https://example.com/home.jpg',
        'profile': 'https://example.com/profile.jpg',
      },
      'messages': [
        {'id': 'm1', 'body': 'sekrè'},
      ],
    });

    await OfflineCache.instance.stripToHomePhotos('user-1', const []);
    final kept = await OfflineCache.instance.load('user-1');
    expect(kept, isNotNull);
    expect((kept!['my_profile'] as Map)['display_name'], 'Kendy');
    expect((kept['app_backgrounds'] as Map)['profile'],
        'https://example.com/profile.jpg');
    expect(kept.containsKey('messages'), isFalse);
  });

  test('paj Profil + fond: premye frame lan sèvi ak kach la', () {
    final profile = File('lib/profile_page.dart').readAsStringSync();
    expect(
      'initialData: AuthService.instance.cachedMyProfile'
          .allMatches(profile)
          .length,
      2,
      reason: 'Profil + Gérer le profil, zewo K vyolè premye frame',
    );
    final background = File('lib/app_background.dart').readAsStringSync();
    expect(background, contains('initialData: AdminService.instance.cachedBackgrounds'));
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('AdminService.instance.preloadBackgrounds()'));
  });
}
