import 'dart:typed_data';

import 'package:app/features/catalog/catalog_image_content.dart';
import 'package:app/features/catalog/catalog_image_header.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;

// Image-only validation vectors, no business records, database, or HTTP calls.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final blank = image.Image(width: 2, height: 3);
  for (final entry in <String, Uint8List>{
    'image/png': image.encodePng(blank),
    'image/jpeg': image.encodeJpg(blank),
  }.entries) {
    test(
      'header dimensions without encoded descriptor getters ${entry.key}',
      () {
        expect(catalogImageDimensions(entry.value, entry.key), (2, 3));
      },
    );
    test('real platform frame decode ${entry.key}', () async {
      await verifyCatalogImageContent(entry.value, entry.key);
    });
  }
  test(
    'malformed payload is rejected rather than trusted by signature',
    () async {
      await expectLater(
        verifyCatalogImageContent(
          Uint8List.fromList([255, 216, 255, ...List.filled(32, 0)]),
          'image/jpeg',
        ),
        throwsFormatException,
      );
    },
  );
  test('encoded byte bound remains four MiB', () {
    final bytes = Uint8List(4 * 1024 * 1024 + 1);
    bytes.setAll(0, [255, 216, 255]);
    expect(
      () => catalogImageDimensions(bytes, 'image/jpeg'),
      throwsFormatException,
    );
  });
  test('oversized header rejected before frame allocation', () {
    final bytes = Uint8List.fromList(image.encodeJpg(blank));
    var found = false;
    for (var i = 0; i + 8 < bytes.length; i++) {
      if (bytes[i] == 255 && bytes[i + 1] == 192) {
        bytes[i + 7] = 35;
        bytes[i + 8] = 40; // width=9000, no 9000-pixel image allocated.
        found = true;
        break;
      }
    }
    expect(found, isTrue);
    expect(
      () => catalogImageDimensions(bytes, 'image/jpeg'),
      throwsFormatException,
    );
  });
  test('animation is rejected before UI frame allocation', () {
    final animation = image.Image(width: 2, height: 3);
    animation.addFrame(image.Image(width: 2, height: 3));
    expect(
      () => catalogImageDimensions(image.encodePng(animation), 'image/png'),
      throwsFormatException,
    );
  });
}
