import 'dart:io';
import 'dart:ui' as ui;

import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/cart/guest_authority_bridge.dart';
import 'package:app/features/orders/guest_authority_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/guest_authority_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GuestProbeFixture f;
  setUpAll(() async {
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    final cairo = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Variable.ttf'));
    await cairo.load();
    for (final font in ['NotoSansArabic', 'NotoSans']) {
      final loader = FontLoader(font)
        ..addFont(rootBundle.load('assets/fonts/$font-Regular.ttf'));
      await loader.load();
    }
  });
  setUp(() async {
    f = GuestProbeFixture();
    await f.initialize();
  });
  tearDown(() => f.close());

  Future<void> show(WidgetTester tester, {String language = 'ar'}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: f.container,
        child: MaterialApp(
          locale: Locale(language),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light,
          home: Scaffold(
            body: RepaintBoundary(
              key: const Key('guest-authority-preview'),
              child: const SingleChildScrollView(child: GuestAuthorityCard()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('guest-authority-action')));
    await tester.pumpAndSettle();
    // Dio's response stream decoder needs the real event loop, not the widget
    // fake clock. Still exercise the actual button/dialog callbacks.
    await tester.tap(find.byKey(const Key('guest-authority-confirm')));
    // Complete the route pop on the fake animation clock BEFORE allowing Dio
    // to consume its real response streams. Do not settle a live busy spinner.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    await tester.pumpAndSettle();
  }

  testWidgets(
    'explicit guest action uses real widget taps and never activates an account',
    (tester) async {
      await show(tester);
      expect(f.adapter.seen, isEmpty);
      final principal = f.db.visitorPrincipalId();
      await confirm(tester);
      expect(find.textContaining('لم يُنشأ حساب'), findsOneWidget);
      expect(f.storage.writes, 1);
      expect(f.db.visitorPrincipalId(), principal);
      expect(f.db.entityRecords('session_user'), isEmpty);
      expect(f.adapter.seen.where((r) => r.method == 'POST'), hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cancel leaves guest unchanged without creating transport credentials',
    (tester) async {
      await show(tester);
      await tester.tap(find.byKey(const Key('guest-authority-action')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(f.adapter.seen, isEmpty);
      expect(f.storage.records, isEmpty);
    },
  );

  testWidgets(
    'scope change while confirmation is open cannot authorize a different warehouse',
    (tester) async {
      await show(tester);
      await tester.tap(find.byKey(const Key('guest-authority-action')));
      await tester.pumpAndSettle();
      f.container
          .read(selectedWarehouseProvider.notifier)
          .select('other-warehouse');
      await tester.tap(find.byKey(const Key('guest-authority-confirm')));
      await tester.pumpAndSettle();
      expect(f.adapter.seen, isEmpty);
      expect(f.storage.records, isEmpty);
    },
  );

  for (final unavailable in ['offline', 'local_company']) {
    testWidgets('$unavailable cannot enable the guest transport button', (
      tester,
    ) async {
      if (unavailable == 'offline') {
        (f.container.read(
          networkSettingsProvider.notifier,
        ) as GuestProbeSettings).replace(
          f.container
              .read(networkSettingsProvider)
              .copyWith(mode: NetworkMode.offline),
        );
      } else {
        f.store.put(
          type: 'company',
          id: guestCompany,
          payload: {'id': guestCompany, 'local_only': true},
        );
      }
      await show(tester);
      final button = tester.widget<FilledButton>(
        find.byKey(const Key('guest-authority-action')),
      );
      expect(button.onPressed, isNull);
      expect(f.adapter.seen, isEmpty);
    });
  }

  testWidgets(
    'account preview is read only and scoped success does not appear after switching identity',
    (tester) async {
      await tester.runAsync(
        () => f.container.read(guestAuthorityBridgeProvider).prepare(),
      );
      f.account();
      f.adapter.seen.clear();
      await show(tester);
      await confirm(tester);
      expect(find.textContaining('لم يُنفذ الربط أو التفعيل'), findsOneWidget);
      expect(f.adapter.seen.every((r) => r.method == 'GET'), true);
      f.container
          .read(selectedWarehouseProvider.notifier)
          .select('other-warehouse');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('guest-authority-status')), findsNothing);
    },
  );

  testWidgets(
    'separate consent saves one canonical operation without sending while sync is disabled',
    (tester) async {
      await tester.runAsync(
        () => f.container.read(guestAuthorityBridgeProvider).prepare(),
      );
      f.account();
      await show(tester);
      await confirm(tester);
      final before = f.adapter.seen.length;
      await tester.ensureVisible(find.byKey(const Key('guest-link-queue')));
      await tester.runAsync(
        () => tester.tap(find.byKey(const Key('guest-link-queue'))),
      );
      await tester.pumpAndSettle();
      expect(f.db.pendingSyncCount(), 0);
      await tester.tap(find.byKey(const Key('guest-link-consent')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      expect(f.db.pendingSyncCount(), 1);
      expect(f.adapter.seen.length, before);
      expect(find.byKey(const Key('guest-link-progress')), findsOneWidget);
      final resume = tester.widget<TextButton>(
        find.byKey(const Key('guest-link-resume')),
      );
      expect(resume.onPressed, isNull);
      expect(f.actor?.id, 'existing-account-1');
      final output = Platform.environment['ALABER_GUEST_UI_EVIDENCE'];
      if (output != null) {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const Key('guest-authority-preview')),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1.5);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory(output).createSync(recursive: true);
          File('$output/guest-link-queued-ar-widget.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    },
  );

  testWidgets(
    'cancelling the second consent does not queue or link the guest',
    (tester) async {
      await tester.runAsync(
        () => f.container.read(guestAuthorityBridgeProvider).prepare(),
      );
      f.account();
      await show(tester);
      await confirm(tester);
      await tester.ensureVisible(find.byKey(const Key('guest-link-queue')));
      await tester.tap(find.byKey(const Key('guest-link-queue')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(f.db.pendingSyncCount(), 0);
      expect(f.adapter.seen.any((r) => r.path == '/guest/link'), false);
    },
  );

  testWidgets(
    'second consent cannot queue after the warehouse changes in its dialog',
    (tester) async {
      await tester.runAsync(
        () => f.container.read(guestAuthorityBridgeProvider).prepare(),
      );
      f.account();
      await show(tester);
      await confirm(tester);
      await tester.ensureVisible(find.byKey(const Key('guest-link-queue')));
      await tester.tap(find.byKey(const Key('guest-link-queue')));
      await tester.pumpAndSettle();
      f.container
          .read(selectedWarehouseProvider.notifier)
          .select('other-warehouse');
      await tester.tap(find.byKey(const Key('guest-link-consent')));
      await tester.pumpAndSettle();
      expect(f.db.pendingSyncCount(), 0);
      expect(f.adapter.seen.any((r) => r.path == '/guest/link'), false);
    },
  );

  testWidgets(
    'failed re-review removes the earlier consent action and requires a fresh successful preview',
    (tester) async {
      final bridge = f.container.read(guestAuthorityBridgeProvider);
      await tester.runAsync(() => bridge.prepare());
      f.account();
      await show(tester);
      await confirm(tester);
      expect(find.byKey(const Key('guest-link-queue')), findsOneWidget);
      final proof = Map<String, String>.from(f.storage.records);
      f.storage.bindingReadFailure = StateError('public-widget-storage-probe');
      await tester.ensureVisible(
        find.byKey(const Key('guest-authority-action')),
      );
      await confirm(tester);
      expect(find.byKey(const Key('guest-link-queue')), findsNothing);
      expect(find.textContaining('لم تكتمل المراجعة'), findsOneWidget);
      expect(bridge.reviewedLink, isNull);
      expect(f.db.pendingSyncCount(), 0);
      expect(f.storage.records, proof);
      f.storage.bindingReadFailure = null;
      await confirm(tester);
      expect(find.byKey(const Key('guest-link-queue')), findsOneWidget);
      expect(f.db.pendingSyncCount(), 0);
      expect(tester.takeException(), isNull);
    },
  );

  for (final language in ['ar', 'en']) {
    testWidgets(
      '390px $language guest card has no overflow and produces scoped widget evidence',
      (tester) async {
        await show(tester, language: language);
        expect(f.adapter.seen, isEmpty);
        final output = Platform.environment['ALABER_GUEST_UI_EVIDENCE'];
        if (output != null) {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const Key('guest-authority-preview')),
          );
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1.5);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            Directory(output).createSync(recursive: true);
            File('$output/guest-bridge-$language-widget.png')
                .writeAsBytesSync(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
