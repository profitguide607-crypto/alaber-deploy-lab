import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:app/core/printing/document_output.dart';
import 'package:app/core/printing/document_actions_panel.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

/// Real Flutter hit-testing/taps, with an explicit fake OS output boundary.
/// No business records, DB or native printer/share/save acceptance is implied.
class _Output extends DocumentOutputPort {
  final calls = <String>[];
  final printedFormats = <PdfPageFormat>[];
  final payloads = <List<int>>[];
  DocumentOutputResult result = DocumentOutputResult.completed;
  bool fail = false;
  Completer<DocumentOutputResult>? pending;
  Future<DocumentOutputResult> _call(
    String key,
    Uint8List bytes,
    void Function() guard,
  ) async {
    guard();
    calls.add(key);
    payloads.add(List.of(bytes));
    if (fail) throw StateError('platform_unavailable');
    return pending == null ? result : pending!.future;
  }

  @override
  Future<DocumentOutputResult> save(Uint8List b, String n, void Function() g) =>
      _call('save', b, g);
  @override
  Future<DocumentOutputResult> sharePdf(
    Uint8List b,
    String n,
    Rect? r,
    void Function() g,
  ) => _call('share', b, g);
  @override
  Future<DocumentOutputResult> printPdf(
    Uint8List b,
    String n,
    void Function() g, {
    PdfPageFormat pageFormat = PdfPageFormat.a5,
  }) {
    printedFormats.add(pageFormat);
    return _call('print', b, g);
  }

  @override
  Future<DocumentOutputResult> saveImages(
    Uint8List b,
    String n,
    Rect? origin,
    void Function() g,
  ) => _call('images', b, g);
}

final _boundary = GlobalKey();
ui.Image? _proofImage;
Widget _host(
  _Output output, {
  bool Function()? current,
  Uint8List? bytes,
  bool canSave = true,
  bool canShare = true,
  bool canPrint = true,
  bool canRaster = true,
  PdfPageFormat pageFormat = PdfPageFormat.a5,
  Locale locale = const Locale('ar'),
  double textScale = 1,
}) {
  return MaterialApp(
    theme: AppTheme.light,
    locale: locale,
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: RepaintBoundary(
      key: _boundary,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'معاينة تنسيق — ${pageFormat == PdfPageFormat.a4 ? 'A4' : 'A5'} (اختبار الواجهة)',
          ),
        ),
        body: DocumentActionsPanel(
          bytes: bytes ?? Uint8List.fromList('%PDF-design-only'.codeUnits),
          fileName: 'design-proof.pdf',
          isCurrent: current ?? () => true,
          output: output,
          canSave: canSave,
          canShare: canShare,
          canPrint: canPrint,
          canRaster: canRaster,
          pageFormat: pageFormat,

          layoutBuilder: (context, top, bottom) => Column(
            children: [
              top,
              Expanded(
                child: Container(
                  key: const ValueKey('preview-paper'),
                  padding: const EdgeInsets.all(12),
                  alignment: Alignment.center,
                  child: _proofImage == null
                      ? const Text('معاينة اختبار فقط')
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: RawImage(
                            image: _proofImage,
                            fit: BoxFit.contain,
                          ),
                        ),
                ),
              ),
              bottom,
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/AlaberPrint-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/AlaberPrint-Bold.ttf'));
    await loader.load();
    final fallback = FontLoader('NotoSansArabic')
      ..addFont(rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf'));
    await fallback.load();
    for (final family in ['NotoSans', 'Roboto']) {
      final latin = FontLoader(family)
        ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
      await latin.load();
    }
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    const path = String.fromEnvironment('R21_A4_PROOF_PNG');
    if (path.isNotEmpty) {
      final codec = await ui.instantiateImageCodec(
        File(path).readAsBytesSync(),
      );
      _proofImage = (await codec.getNextFrame()).image;
      codec.dispose();
    }
  });
  tearDownAll(() {
    _proofImage?.dispose();
    _proofImage = null;
  });
  testWidgets(
    'every PDF output button is present once and actually hit-tests its handler',
    (tester) async {
      final output = _Output();
      await tester.pumpWidget(_host(output));
      await tester.pumpAndSettle();
      for (final kind in ['save', 'share', 'print', 'images']) {
        final button = find.byKey(ValueKey('document-$kind'));
        expect(button, findsOneWidget);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(output.calls.last, kind);
      }
      expect(output.calls, ['save', 'share', 'print', 'images']);
      expect(output.printedFormats.single, PdfPageFormat.a5);
      expect(
        output.payloads.every(
          (b) => String.fromCharCodes(b) == '%PDF-design-only',
        ),
        true,
      );
    },
  );
  testWidgets(
    'footer actions lie below preview on a narrow phone without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_host(_Output()));
      await tester.pumpAndSettle();
      final paper = tester.getRect(find.byKey(const ValueKey('preview-paper')));
      final footer = tester.getRect(
        find.byKey(const ValueKey('document-bottom-actions')),
      );
      final top = tester.getRect(
        find.byKey(const ValueKey('document-top-actions')),
      );
      expect(top.bottom, lessThanOrEqualTo(paper.top));
      expect(footer.top, greaterThanOrEqualTo(paper.bottom));
      expect(tester.takeException(), isNull);
      const dir = String.fromEnvironment('R21_PREVIEW_EVIDENCE_DIR');
      if (dir.isNotEmpty) {
        await tester.runAsync(() async {
          final repaint =
              _boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await repaint.toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory(dir).createSync(recursive: true);
          File('$dir/widget-preview-bottom-actions.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
          image.dispose();
        });
      }
    },
  );
  testWidgets('busy state rejects repeated taps and disables every output', (
    tester,
  ) async {
    final output = _Output()..pending = Completer<DocumentOutputResult>();
    await tester.pumpWidget(_host(output));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('document-save')));
    await tester.pump();
    for (final kind in ['save', 'share', 'print', 'images']) {
      final button = tester.widget(find.byKey(ValueKey('document-$kind')));
      final onPressed = button is IconButton
          ? button.onPressed
          : (button as ButtonStyleButton).onPressed;
      expect(onPressed, isNull);
    }
    expect(output.calls, ['save']);
    output.pending!.complete(DocumentOutputResult.completed);
    await tester.pumpAndSettle();
  });
  testWidgets('cancelled save cannot show a success message', (tester) async {
    final output = _Output()..result = DocumentOutputResult.cancelled;
    await tester.pumpWidget(_host(output));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('document-save')));
    await tester.pumpAndSettle();
    expect(find.text('أُلغيت العملية دون إعلان نجاح.'), findsOneWidget);
    expect(find.text('اكتملت العملية.'), findsNothing);
  });
  testWidgets('unknown OS handoff is not promoted to completed output', (
    tester,
  ) async {
    final output = _Output()..result = DocumentOutputResult.unconfirmed;
    await tester.pumpWidget(_host(output));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('document-share')));
    await tester.pumpAndSettle();
    expect(find.text('اكتملت العملية.'), findsNothing);
    expect(find.textContaining('لم يتأكد'), findsOneWidget);
  });
  testWidgets('platform failure releases controls for a deliberate retry', (
    tester,
  ) async {
    final output = _Output()..fail = true;
    await tester.pumpWidget(_host(output));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('document-print')));
    await tester.pumpAndSettle();
    expect(find.textContaining('تعذرت العملية'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('document-print')))
          .onPressed,
      isNotNull,
    );
  });
  testWidgets('session change blocks output before crossing the OS boundary', (
    tester,
  ) async {
    var current = true;
    final output = _Output();
    await tester.pumpWidget(_host(output, current: () => current));
    await tester.pumpAndSettle();
    current = false;
    await tester.tap(find.byKey(const ValueKey('document-share')));
    await tester.pumpAndSettle();
    expect(output.calls, isEmpty);
    expect(find.text('اكتملت العملية.'), findsNothing);
  });
  testWidgets(
    'unsupported actions are absent rather than clickable dead controls',
    (tester) async {
      await tester.pumpWidget(
        _host(_Output(), canPrint: false, canRaster: false, canShare: false),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('document-save')), findsOneWidget);
      for (final k in ['share', 'print', 'images']) {
        expect(find.byKey(ValueKey('document-$k')), findsNothing);
      }
    },
  );
  testWidgets(
    'mobile export uses supported handoff while bottom labels remain concise',
    (tester) async {
      await tester.pumpWidget(_host(_Output(), canSave: false));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('document-save')), findsOneWidget);
      expect(find.text('تصدير PDF'), findsOneWidget);
      expect(find.text('مشاركة'), findsOneWidget);
      expect(find.text('حفظ'), findsOneWidget);
      expect(find.byKey(const ValueKey('document-share')), findsOneWidget);
    },
  );
  testWidgets('Linux hides unsupported file share while save remains usable', (
    tester,
  ) async {
    final output = _Output();
    await tester.pumpWidget(
      _host(
        output,
        canSave: DocumentOutputSupport.canSave(
          web: false,
          platform: TargetPlatform.linux,
        ),
        canShare: DocumentOutputSupport.canShare(
          web: false,
          platform: TargetPlatform.linux,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('document-share')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('document-save')));
    await tester.pumpAndSettle();
    expect(output.calls, ['save']);
  });
  test('save and file-share support is explicit across every platform', () {
    for (final platform in TargetPlatform.values) {
      expect(
        DocumentOutputSupport.canSave(web: true, platform: platform),
        true,
      );
      expect(
        DocumentOutputSupport.canShare(web: true, platform: platform),
        false,
      );
      expect(
        DocumentOutputSupport.canSave(web: false, platform: platform),
        {
          TargetPlatform.linux,
          TargetPlatform.macOS,
          TargetPlatform.windows,
        }.contains(platform),
      );
      expect(
        DocumentOutputSupport.canShare(web: false, platform: platform),
        {
          TargetPlatform.android,
          TargetPlatform.iOS,
          TargetPlatform.macOS,
          TargetPlatform.windows,
        }.contains(platform),
      );
    }
  });
  testWidgets(
    'reports dispatch A4 without changing compact document defaults',
    (tester) async {
      final output = _Output();
      await tester.pumpWidget(_host(output, pageFormat: PdfPageFormat.a4));
      await tester.pumpAndSettle();
      expect(find.byTooltip('طباعة'), findsOneWidget);
      expect(find.text('طباعة A4'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('document-print')));
      await tester.pumpAndSettle();
      expect(output.printedFormats.single, PdfPageFormat.a4);
      expect(output.calls, ['print']);
    },
  );
  testWidgets(
    'physical top-right export and top-left print survive RTL and LTR',
    (tester) async {
      for (final locale in [const Locale('ar'), const Locale('en')]) {
        await tester.pumpWidget(_host(_Output(), locale: locale));
        await tester.pumpAndSettle();
        final print = tester.getRect(
          find.byKey(const ValueKey('document-print')),
        );
        final export = tester.getRect(
          find.byKey(const ValueKey('document-save')),
        );
        expect(print.right, lessThan(export.left));
        for (final kind in ['save', 'print']) {
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('document-bottom-actions')),
              matching: find.byKey(ValueKey('document-$kind')),
            ),
            findsNothing,
          );
        }
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('document-bottom-actions')),
            matching: find.text(locale.languageCode == 'ar' ? 'حفظ' : 'Save'),
          ),
          findsOneWidget,
        );
      }
    },
  );
  testWidgets('image save and PDF export call different outputs exactly once', (
    tester,
  ) async {
    final output = _Output();
    await tester.pumpWidget(_host(output));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('document-images')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('document-save')));
    await tester.pumpAndSettle();
    expect(output.calls, ['images', 'save']);
  });
  testWidgets(
    'mobile PDF export uses share adapter rather than unsupported save dialog',
    (tester) async {
      final output = _Output();
      await tester.pumpWidget(_host(output, canSave: false));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('document-save')));
      await tester.pumpAndSettle();
      expect(output.calls, ['share']);
    },
  );
  testWidgets('compact actions fit a small phone and desktop with large text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final size in [const Size(320, 740), const Size(1280, 800)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(_host(_Output(), textScale: 1.6));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final kind in ['save', 'share', 'print', 'images']) {
        expect(find.byKey(ValueKey('document-$kind')), findsOneWidget);
      }
    }
  });
  testWidgets(
    'output uses the frozen preview bytes, not a mutated caller buffer',
    (tester) async {
      final output = _Output();
      final source = Uint8List.fromList('%PDF-original'.codeUnits);
      await tester.pumpWidget(_host(output, bytes: source));
      await tester.pumpAndSettle();
      source[5] = 88;
      await tester.tap(find.byKey(const ValueKey('document-save')));
      await tester.pumpAndSettle();
      expect(String.fromCharCodes(output.payloads.single), '%PDF-original');
    },
  );
}
