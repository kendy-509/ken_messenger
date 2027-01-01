import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/admin_service.dart';
import 'package:ken_messenger/cached_image.dart';
import 'package:ken_messenger/offline_cache.dart';

void main() {
  test('pwen 18: repons pasyèl pa efase bio/aura/foto/anivèsè/intro', () {
    final known = {
      'photo_url': 'r2://avatar/a.jpg?v=200',
      'bio': 'Bio mwen',
      'aura_id': 'gold',
      'triptych_urls': ['a', 'b'],
      'birthday_day': 24,
      'birthday_month': 12,
      'intro_audio_url': 'r2://intro.m4a',
    };
    final merged = kenMergeProfileKeepKnown(known, {
      'photo_url': null,
      'bio': '',
      'aura_id': null,
      'triptych_urls': [],
      'birthday_day': null,
      'birthday_month': null,
      'intro_audio_url': null,
      'display_name': 'Kendy',
    });
    expect(merged['bio'], 'Bio mwen');
    expect(merged['aura_id'], 'gold');
    expect(merged['photo_url'], contains('v=200'));
    expect(merged['triptych_urls'], ['a', 'b']);
    expect(merged['birthday_day'], 24);
    expect(merged['intro_audio_url'], isNotNull);
    expect(merged['display_name'], 'Kendy');
  });

  test('pwen 17: background pasyèl kenbe lòt fond lan', () {
    const known = AppBackgrounds(homeUrl: 'home2', profileUrl: 'prof2');
    const partial = AppBackgrounds(homeUrl: 'home3');
    final merged = partial.keepKnown(known);
    expect(merged.homeUrl, 'home3');
    expect(merged.profileUrl, 'prof2');
  });

  test('pwen 16/17: vèsyon URL + dènye jenerasyon gen priyorite', () {
    expect(CachedImageCache.urlVersion('https://x/a.jpg?v=123'), 123);
    expect(CachedImageCache.urlVersion('https://x/a.jpg'), 0);
    final src = File('lib/cached_image.dart').readAsStringSync();
    expect(src, contains('_permanentGenerations[stableFileNameFor(url)]'));
    expect(src, contains('urlVersion(url) < previousVersion'));
    // retry pa efase kach la anvan siksè
    final retry = src.substring(src.indexOf('retryDownload'));
    expect(retry.contains('await f.delete'), isFalse);
  });
}
