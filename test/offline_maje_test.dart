import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/contact_display.dart';

void main() {
  test('aperçu a pa janm maske, menm 1 segond, online kou offline', () {
    // Egzijans Kendy 2026-12-19 22:25: ba gri a pa dwe parèt
    // menm pou 1 segond pandan senkronizasyon an.
    expect(shouldMaskPreview(synced: false, refreshFailed: false), isFalse);
    expect(shouldMaskPreview(synced: true, refreshFailed: false), isFalse);
    expect(shouldMaskPreview(synced: false, refreshFailed: true), isFalse);
  });

  test('foto pwofil piblik chanje enstantaneman nan kontak la', () {
    final contacts = [
      {'contact_name': 'Bernard', 'contact_phone': '+50900000000', 'profile_id': 'p1', 'photo_url': 'old'},
      {'contact_name': 'Lòt', 'contact_phone': '+50911111111', 'profile_id': 'p2', 'photo_url': 'x'},
    ];
    final next = applyProfilePhotoToContacts(contacts, {'id': 'p1', 'phone': '+50900000000', 'photo_url': 'new'});
    expect(next[0]['photo_url'], 'new');
    expect(next[1]['photo_url'], 'x');
  });
}
