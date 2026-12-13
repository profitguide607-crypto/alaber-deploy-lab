import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:app/features/catalog/catalog_image_content.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<Uint8List> png(int width, int height) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawColor(const ui.Color(0xff16466b), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    try {
      return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
          .asUint8List();
    } finally {
      image.dispose();
      picture.dispose();
    }
  }

  test(
    'valid PNG content is actually decoded without upload or persistence',
    () async {
      await verifyCatalogImageContent(await png(2, 2), 'image/png');
    },
  );
  test('signature-shaped but truncated image fails decoding', () async {
    final bytes = Uint8List.fromList([
      137,
      80,
      78,
      71,
      13,
      10,
      26,
      10,
      ...List.filled(24, 0),
    ]);
    await expectLater(
      verifyCatalogImageContent(bytes, 'image/png'),
      throwsFormatException,
    );
  });
  test('dimension limit rejects oversized decoded content', () async {
    await expectLater(
      verifyCatalogImageContent(await png(8193, 1), 'image/png'),
      throwsFormatException,
    );
  });
}
