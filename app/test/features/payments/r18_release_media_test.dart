import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:app/features/account/release_icon_bundle.dart';
import 'package:app/core/widgets/image_reference_field.dart';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('release icon package contains hashed launcher assets and never payment data', () async {
    // Pixel fixture in memory only, never product data or a generated business DB.
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawColor(const ui.Color(0xff16466b), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(512, 512);
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final bundle = await buildReleaseIconBundle(
      'data:image/png;base64,${base64Encode(data!.buffer.asUint8List())}',
    );
    final archive = ZipDecoder().decodeBytes(bundle);
    final manifest = jsonDecode(
      utf8.decode(archive.findFile('release-icon-manifest.json')!.content),
    ) as Map;
    expect(manifest['requires_reviewed_rebuild'], true);
    expect(manifest['changes_bank_or_company_icons'], false);
    final assets = manifest['assets'] as Map;
    expect(assets.length, 34);
    for (final e in assets.entries) {
      final bytes = archive.findFile(e.key as String)!.content;
      expect(sha256.convert(bytes).toString(), e.value['sha256']);
      final payload = (e.key as String).endsWith('.ico')
          ? bytes.sublist(22)
          : bytes;
      if ((e.key as String).endsWith('.ico')) {
        final header = ByteData.sublistView(Uint8List.fromList(bytes));
        expect(header.getUint16(2, Endian.little), 1);
        expect(header.getUint32(18, Endian.little), 22);
      }
      final info = ByteData.sublistView(Uint8List.fromList(payload));
      expect(info.getUint32(16), e.value['pixels']);
      expect(info.getUint32(20), e.value['pixels']);
      expect(
        payload[25],
        2,
        reason: 'RGB PNG without alpha for iOS launcher assets',
      );
      final codec = await ui.instantiateImageCodec(Uint8List.fromList(payload));
      final decoded = await codec.getNextFrame();
      expect(decoded.image.width, e.value['pixels']);
      expect(decoded.image.height, e.value['pixels']);
      decoded.image.dispose();
      codec.dispose();
      expect((e.key as String).contains('payment'), false);
    }
  });
  test(
    'release icon cannot be a link or data from a remote bank image',
    () => expect(
      () => buildReleaseIconBundle('https://example.invalid/bank.png'),
      throwsFormatException,
    ),
  );
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
  );
  for (final failure in [false, true]) {
    testWidgets(
      'cloud image ${failure ? 'failure retains old reference' : 'success publishes only public URL'}',
      (tester) async {
        final controller = TextEditingController();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ImageReferenceField(
                controller: controller,
                allowLocal: false,
                selectFile: () async => XFile.fromData(
                  png,
                  name: 'icon.png',
                  mimeType: 'image/png',
                ),
                uploadImage: (bytes, mime, name) async {
                  expect(bytes.length, png.length);
                  expect(mime, 'image/png');
                  if (failure) throw const FormatException('not configured');
                  return 'https://cdn.invalid/company-media/c/bank/b1/asset';
                },
              ),
            ),
          ),
        );
        await tester.tap(find.text('اختيار الأيقونة'));
        await tester.pumpAndSettle();
        expect(
          controller.text,
          failure ? '' : 'https://cdn.invalid/company-media/c/bank/b1/asset',
        );
        expect(controller.text.startsWith('data:'), false);
        if (failure) {
          expect(
            find.text('تعذر رفع الصورة. راجع الاتصال وخدمة التخزين المعتمدة.'),
            findsOneWidget,
          );
        }
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
      },
    );
  }
}
