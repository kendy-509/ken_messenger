import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/contact_display.dart';

void main() {
  test('aperçu maske sèlman jous refresh la rezoud', () {
    expect(shouldMaskPreview(synced: false, refreshFailed: false), isTrue);
    expect(shouldMaskPreview(synced: true, refreshFailed: false), isFalse);
    // Offline: echèk rezo a demaske aperçu kach la.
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
