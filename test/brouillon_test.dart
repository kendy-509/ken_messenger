import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/offline_cache.dart';

/// Kendy: mesaj anrejistre ki poko ale (brouillon). Si li kòmanse
/// ekri yon mesaj, li soti nan diskisyon an, ale Akèy oswa kite
/// APK a, li dwe wè mesaj la nan chan an pou l fini kontinye l.
void main() {
  test('brouillon an sove nan kach la epi li rechaje apre relouvri',
      () async {
    final dir = await Directory.systemTemp.createTemp('km_draft_test');
    addTearDown(() => dir.delete(recursive: true));
    OfflineCache.instance.overrideDirectory = dir;
    addTearDown(() => OfflineCache.instance.overrideDirectory = null);

    // Ekri brouillon an (saveDraft -> saveMerged 'drafts').
    await OfflineCache.instance.saveMerged('user-1', {
      'drafts': {'other:abc': 'Bonjou, m ap vini demen'},
    });
    final loaded = await OfflineCache.instance.load('user-1');
    expect((loaded?['drafts'] as Map)['other:abc'],
        'Bonjou, m ap vini demen');

    // Lòt kont pa janm wè brouillon an.
    expect(await OfflineCache.instance.load('user-2'), isNull);

    // Voye mesaj la / efase tèks la: brouillon an disparèt.
    await OfflineCache.instance.saveMerged('user-1', {
      'drafts': <String, String>{},
    });
    final cleared = await OfflineCache.instance.load('user-1');
    expect((cleared?['drafts'] as Map), isEmpty);
  });

  test('dekoneksyon efase brouillon yo ak rès kach la', () async {
    final dir = await Directory.systemTemp.createTemp('km_draft_test2');
    addTearDown(() => dir.delete(recursive: true));
    OfflineCache.instance.overrideDirectory = dir;
    addTearDown(() => OfflineCache.instance.overrideDirectory = null);

    await OfflineCache.instance.save('user-1', {
      'owner': 'user-1',
      'drafts': {'other:abc': 'tèks prive'},
    });
    await OfflineCache.instance.stripToHomePhotos('user-1', const []);
    final kept = await OfflineCache.instance.load('user-1');
    expect(kept?['drafts'], isNull);
  });

  test('chat_page: sove chak chanjman, remete lè retounen, sove lè soti',
      () {
    final page = File('lib/chat_page.dart').readAsStringSync();
    // Kle stab pa lòt moun lan, chan admin lan apa.
    expect(page, contains("'other:\${widget.otherId}'"));
    expect(page, contains("'support:"));
    // Remete brouillon an nan chan an (demaraj + apre kach chaje),
    // sèlman si moun lan poko ekri anyen.
    expect(page, contains('_restoreDraft();'));
    expect(page, contains('if (_composer.text.isNotEmpty) return;'));
    // Chak frape klavye sove; voye a vide chan an = brouillon efase.
    expect(page,
        contains('ChatService.instance.saveDraft(_draftKey, _composer.text);'));
    // Soti nan diskisyon an: dènye eta a ekri touswit.
    expect(page, contains('ChatService.instance.flushDrafts();'));
  });

  test('chat_service: brouillon pa diskisyon, pèsistan, pa sou sèvè', () {
    final service = File('lib/chat_service.dart').readAsStringSync();
    expect(service, contains('String? draftFor(String draftKey)'));
    expect(service, contains('void saveDraft(String draftKey, String text)'));
    expect(service, contains('void flushDrafts()'));
    // Chaje apati kach la + antre nan snapshot la (background/kite APK).
    expect(service, contains("final drafts = data['drafts'];"));
    expect(service,
        contains("'drafts': Map<String, String>.from(_drafts),"));
    // Chanjman kont efase brouillon ansyen kont lan nan memwa.
    expect(service, contains('_drafts.clear();'));
  });
}
