import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Optional source/license proof. No app build, network, database or business IO.
// Run with R18_FONT_DIR and R18_PROOF_DIR dart-defines. Does not alter themes.
void main() {
  const input = String.fromEnvironment('R18_FONT_DIR');
  const output = String.fromEnvironment('R18_PROOF_DIR');
  Future<void> fonts() async {
    for (final entry in {
      'ProofCairo': '$input/Cairo-variable.ttf',
      'ProofOutfit': '$input/Outfit-variable.ttf',
      'ProofNoto': 'assets/fonts/NotoSansArabic-Regular.ttf',
      'ProofLatin': 'assets/fonts/NotoSans-Regular.ttf',
    }.entries) {
      final loader = FontLoader(entry.key)
        ..addFont(
          Future.value(
            ByteData.sublistView(await File(entry.value).readAsBytes()),
          ),
        );
      await loader.load();
    }
  }

  Widget card(String name, String heading, {bool latin = false}) => Container(
    margin: const EdgeInsets.symmetric(vertical: 10),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xffd4af37)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          name,
          textDirection: TextDirection.ltr,
          style: const TextStyle(
            fontFamily: 'ProofLatin',
            fontSize: 16,
            color: Color(0xff626773),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          latin ? 'Orders & account — 225 YER' : 'إدارة الشركات ومراكز التكلفة',
          style: TextStyle(
            fontFamily: heading,
            fontFamilyFallback: const ['ProofNoto', 'ProofLatin'],
            fontSize: 28,
            fontWeight: FontWeight.w600,
            height: 1.5,
          ),
        ),
        Text(
          latin
              ? 'Outfit Latin only; Arabic stays Noto'
              : 'مسودة ضريبة المبيعات — تم الحفظ',
          style: TextStyle(
            fontFamily: heading,
            fontFamilyFallback: const ['ProofNoto', 'ProofLatin'],
            fontSize: 22,
            height: 1.6,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'بقيت النصوص الأساسية بخط التطبيق الحالي: المزامنة معلّقة للمراجعة. حساب البنك والمحفظة — ١٢٣٤٥٦٧٨٩٠ / ORD-0001.',
          style: TextStyle(
            fontFamily: 'ProofNoto',
            fontFamilyFallback: ['ProofLatin'],
            fontSize: 17,
            height: 1.7,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton(
              onPressed: () {},
              child: const Text(
                'حفظ مسودة فقط',
                style: TextStyle(fontFamily: 'ProofNoto', fontSize: 16),
              ),
            ),
            OutlinedButton(
              onPressed: () {},
              child: const Text(
                'موافق',
                style: TextStyle(fontFamily: 'ProofNoto', fontSize: 16),
              ),
            ),
          ],
        ),
      ],
    ),
  );
  testWidgets(
    'licensed font comparison uses real Flutter shaping without application build',
    (t) async {
      await t.runAsync(fonts);
      t.view.physicalSize = const Size(1000, 1500);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final key = GlobalKey();
      await t.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: RepaintBoundary(
              key: key,
              child: Scaffold(
                backgroundColor: const Color(0xfff7f7f5),
                body: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'معاينة خطوط لمكونات الواجهة فقط، وليست قبول التطبيق الكامل',
                        style: TextStyle(
                          fontFamily: 'ProofNoto',
                          fontSize: 22,
                          height: 1.5,
                        ),
                      ),
                      card('Current Noto Sans Arabic', 'ProofNoto'),
                      card('Candidate Cairo — headings only', 'ProofCairo'),
                      card(
                        'Outfit — Latin only; not an Arabic replacement',
                        'ProofOutfit',
                        latin: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      if (output.isNotEmpty) {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await t.runAsync(() async {
          final image = await boundary.toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$output/typography-flutter-proof.png')
              .writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }
    },
    skip: input.isEmpty,
  );
  for (final size in [320.0, 360.0, 480.0]) {
    testWidgets(
      'Cairo heading with current body at mobile width $size and large text',
      (t) async {
        await t.runAsync(fonts);
        t.view.physicalSize = Size(size, 1600);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        await t.pumpWidget(
          MaterialApp(
            builder: (_, child) => MediaQuery(
              data: MediaQueryData(
                size: Size(size, 1600),
                textScaler: TextScaler.linear(1.5),
              ),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: child!,
              ),
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: card('Cairo candidate', 'ProofCairo'),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      },
      skip: input.isEmpty,
    );
  }
}
