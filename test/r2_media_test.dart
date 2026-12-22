import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/r2_media_service.dart';

void main() {
  test('isRef detects r2:// references only', () {
    expect(R2MediaService.isRef('r2://chat/u1/m1.jpg'), isTrue);
    expect(R2MediaService.isRef('https://example.supabase.co/storage/v1/x.jpg'), isFalse);
    expect(R2MediaService.isRef(null), isFalse);
    expect(R2MediaService.isRef(''), isFalse);
  });

  test('keyFromRef strips ?v= and blocks path traversal', () {
    expect(
      R2MediaService.keyFromRef('r2://avatar/u1/avatar.jpg?v=12345'),
      'avatar/u1/avatar.jpg',
    );
    expect(R2MediaService.keyFromRef('r2://../secret'), isNull);
    expect(R2MediaService.keyFromRef('r2:///abs/path'), isNull);
    expect(R2MediaService.keyFromRef('https://a/b.jpg'), isNull);
  });

  test('resolve returns https URL unchanged (dual-read)', () async {
    const legacy = 'https://example.supabase.co/storage/v1/object/public/chat-media/a.jpg';
    expect(await R2MediaService.instance.resolve(legacy), legacy);
    expect(await R2MediaService.instance.resolve(''), isNull);
    expect(await R2MediaService.instance.resolve(null), isNull);
  });

  test('contentTypeForExtension maps common media types', () {
    expect(R2MediaService.contentTypeForExtension('jpg'), 'image/jpeg');
    expect(R2MediaService.contentTypeForExtension('.MP4'), 'video/mp4');
    expect(R2MediaService.contentTypeForExtension('m4a'), 'audio/mp4');
    expect(R2MediaService.contentTypeForExtension('pdf'), 'application/pdf');
    expect(R2MediaService.contentTypeForExtension('xyz'), 'application/octet-stream');
  });
}
