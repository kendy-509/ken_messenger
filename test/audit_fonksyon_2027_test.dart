import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

String src(String p) => File(p).readAsStringSync();

void main() {
  test('Intro pil: fon fonse + tèks blan, pa ActionChip nwa', () {
    final s = src('lib/vag3_widgets.dart');
    expect(s, contains('0xFF2E1065'));
    expect(s, contains('color: Colors.white'));
    expect(s.contains('ActionChip('), isFalse);
  });
  test('Triptych upload sere bytes permanent touswit', () {
    expect(src('lib/profile_page.dart'),
        contains('storeBytes(ref, bytes, permanent: true)'));
    expect(src('lib/ken_features.dart'), contains('storeBytes(ref, bytes'));
  });
  test('Foto echwe dekode: retryDownload fòse', () {
    final s = src('lib/cached_image.dart');
    expect(s, contains('retryDownload'));
    expect(s, contains('R2MediaService.instance.invalidate(url)'));
  });
  test('Clear discussion: pakè 100, verifye pa konvèsasyon, anti-resirèksyon',
      () {
    final s = src('lib/chat_service.dart');
    expect(s, contains('const chunkSize = 100;'));
    expect(s, contains(".eq('conversation_id', conversationId)"));
    expect(s, contains('deletedIds.addAll(_deletedForMeIds)'));
    expect(s, contains('visibleLast'));
  });
  test('Clear discussion admin sèlman + erè vizib', () {
    final s = src('lib/chat_page.dart');
    expect(s, contains('AdminService.instance.iAmAdmin'));
    expect(s, contains('_showError(e)'));
  });
  test('Vèsyon rete 1.0.15+23', () {
    expect(src('pubspec.yaml'), contains('version: 1.0.15+23'));
  });
}
