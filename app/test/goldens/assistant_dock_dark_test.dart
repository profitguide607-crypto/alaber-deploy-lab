import 'dart:io';

import 'package:app/modules/assistant/domain/assistant_appearance.dart';
import 'package:app/modules/assistant/domain/assistant_intent.dart';
import 'package:app/modules/assistant/presentation/assistant_floating_dock.dart';
import 'package:flutter/material.dart';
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

  testWidgets('floating icon keeps contrast on the dark surface', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 620));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          fontFamily: kArabic,
          colorSchemeSeed: const Color(0xFF16466B),
        ),
        home: Scaffold(
          body: AssistantFloatingDock(
            appearance: const AssistantAppearance(
              x: .9,
              y: .55,
              persona: AssistantPersona.merchant,
            ),
            persona: AssistantPersona.merchant,
            onSave: (_) => true,
            avatar: const SizedBox.shrink(),
            tooltip: 'مساعدك الذكي',
            onOpen: () {},
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (var i = 0; i < 4; i++)
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      title: Text('طلب ${1000 + i}'),
                      subtitle: const Text('قيد التجهيز · YER'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('assistant_dock_dark.png'),
    );
  });
}
