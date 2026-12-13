import 'dart:io';
import 'dart:ui' as ui;

import 'package:app/modules/assistant/domain/assistant_appearance.dart';
import 'package:app/modules/assistant/domain/assistant_intent.dart';
import 'package:app/modules/assistant/presentation/assistant_floating_dock.dart';
import 'package:app/modules/assistant/presentation/assistant_glyph.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const String kArabic = 'NotoSansArabic';

Future<void> _load(String family, List<String> paths) async {
  final loader = FontLoader(family);
  var any = false;
  for (final p in paths) {
    final f = File(p);
    if (f.existsSync()) {
      loader.addFont(
        Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)),
      );
      any = true;
    }
  }
  if (any) await loader.load();
}

Future<void> _shot(WidgetTester t, Key key, String name) async {
  final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('build/captures')..createSync(recursive: true);
    File('${dir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    await _load(kArabic, [
      '/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf',
      '/usr/share/fonts/truetype/noto/NotoSansArabic-Bold.ttf',
    ]);
    await _load('MaterialIcons', [
      '/home/user/sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
  });

  testWidgets('commerce glyph sheet at small sizes', (t) async {
    const navy = Color(0xFF16466B);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: kArabic,
          colorSchemeSeed: navy,
        ),
        home: RepaintBoundary(
          key: const Key('sheet'),
          child: ColoredBox(
            color: const Color(0xFFF7F7F5),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'أيقونات المساعد — 24 / 32 / 42 بكسل',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  for (final persona in AssistantPersona.values) ...[
                    Row(
                      children: [
                        SizedBox(
                          width: 92,
                          child: Text(
                            assistantGlyphLabel(
                              assistantGlyphFor(persona),
                              ar: true,
                            ),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        for (final size in <double>[24, 32, 42])
                          Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                color: navy,
                                shape: BoxShape.circle,
                              ),
                              child: Padding(
                                padding: EdgeInsets.all(size * .22),
                                child: AssistantGlyph(
                                  kind: assistantGlyphFor(persona),
                                  size: size,
                                ),
                              ),
                            ),
                          ),
                        const Spacer(),
                        AssistantMark(persona: persona, size: 48),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                  const Text(
                    'شبكة 24، سماكة 1.8، بلا تدرّج أو ظل داخلي — تبقى واضحة صغيرة',
                    style: TextStyle(fontSize: 11, color: Color(0xFF626773)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await _shot(t, const Key('sheet'), 'assistant-glyph-sheet');
    // 4 personas x 3 sizes on discs + 4 persona marks.
    expect(find.byType(AssistantGlyph), findsNWidgets(16));
  });

  testWidgets('floating icon over store content, before and after drag', (
    t,
  ) async {
    var value = const AssistantAppearance(
      x: .86,
      y: .72,
      persona: AssistantPersona.merchant,
    );
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: kArabic,
          colorSchemeSeed: const Color(0xFF16466B),
        ),
        home: RepaintBoundary(
          key: const Key('dock'),
          child: SizedBox(
            width: 390,
            height: 700,
            child: StatefulBuilder(
              builder: (context, update) => AssistantFloatingDock(
                appearance: value,
                onSave: (next) {
                  update(() => value = next);
                  return true;
                },
                persona: value.persona,
                avatar: const SizedBox.shrink(),
                tooltip: 'مساعدك الذكي',
                onOpen: () {},
                child: ColoredBox(
                  color: const Color(0xFFF7F7F5),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (var i = 0; i < 6; i++)
                        Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFFDCE6EF),
                              child: Icon(Icons.inventory_2_outlined),
                            ),
                            title: Text('منتج تجريبي ${i + 1}'),
                            subtitle: const Text(
                              'YER 12,000 · المستودع الرئيسي',
                            ),
                            trailing: FilledButton(
                              onPressed: () {},
                              child: const Text('إضافة'),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await _shot(t, const Key('dock'), 'assistant-dock-rest');
    await t.drag(
      find.byKey(const Key('assistant-floating-hit-target')),
      const Offset(-120, -240),
    );
    await t.pumpAndSettle();
    expect(value.x, lessThan(.86));
    expect(value.y, lessThan(.72));
    await _shot(t, const Key('dock'), 'assistant-dock-moved');
  });
}
