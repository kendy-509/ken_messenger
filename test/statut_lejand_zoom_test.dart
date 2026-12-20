import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Statut: lejand + zoom', () {
    final page = File('lib/status_page.dart').readAsStringSync();

    test('lejand lan anba sou foto a, pa sou chan repons lan', () {
      // Foto + videyo: lejand lan nan zòn foto a, bottom 18,
      // ak kle a, fond nwa transparan.
      expect("ValueKey('status-caption')".allMatches(page).length, 2);
      expect('bottom: 18,'.allMatches(page).length, greaterThanOrEqualTo(2));
      expect(page.contains('bottom: 108'), isFalse);
      // Chan repons lan anba zòn foto a apa: Expanded foto a,
      // apre SafeArea chan an.
      final expanded = page.indexOf('child: Stack(');
      final replyBar = page.indexOf('Chan repons lan / chips yo ANBA');
      expect(expanded, greaterThan(0));
      expect(replyBar, greaterThan(expanded));
    });

    test('zoom: lage dwèt la dezoume, foto a retounen nòmal', () {
      final end = page.substring(page.indexOf('onInteractionEnd'));
      expect(end.contains('_zoomed = false;'), isTrue);
      expect(end.contains('_zoomController.value = Matrix4.identity();'),
          isTrue);
      // Ansyen konpòtman an (rete zoom apre lage) disparèt.
      expect(page.contains('_zoomed = scale > 1.01;'), isFalse);
    });
  });
}
