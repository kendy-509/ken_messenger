import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('statut videyo: pa ekran nwa, poster + ti endikatè diskrè', () {
    final src = File('lib/status_page.dart').readAsStringSync();
    // Chajman an background, re-esè otomatik lè siyal la monte.
    expect(src, contains('unawaited(_initVideo(controller, item, itemSeq))'));
    expect(src, contains('attempt >= 4'));
    // Fond degrade + foto flou, pa ekran nwa ak gwo sèk nan mitan.
    expect(src, contains('ImageFilter.blur'));
    expect(src, isNot(contains(
        ': const CircularProgressIndicator(color: Colors.white)')));
    // Ti endikatè diskrè sou videyo a pandan chajman an.
    expect(src, contains('if (buffering)'));
    expect(src, contains('strokeWidth: 2.2'));
    // Ba pwogrè a tann videyo a, statut la pa pase anvan yo wè l.
    expect(src, contains('if (video == null || !video.value.isInitialized) return;'));
  });
}
