import 'dart:io';
import 'dart:ui' as ui;

import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/auth/sign_in_screen.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Anonymous extends SessionController {
  @override
  Future<SessionUser?> build() async => null;
}

class _Customer extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'existing-customer',
    email: '',
    companyRoles: {
      'store-a': CompanyRoleScope(
        roles: ['customer'],
        permissions: ['catalog:read', 'orders:read'],
      ),
    },
  );
}

class _Manager extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'existing-manager',
    email: '',
    companyRoles: {
      'store-a': CompanyRoleScope(
        roles: ['admin'],
        permissions: ['companies:manage'],
      ),
      'store-b': CompanyRoleScope(
        roles: ['admin'],
        permissions: ['companies:manage'],
      ),
    },
  );
}

const stores = [
  StoreCompany(
    id: 'store-a',
    nameAr: 'نطاق أ',
    nameEn: 'Same store name',
    currency: 'YER',
  ),
  StoreCompany(
    id: 'store-b',
    nameAr: 'نطاق ب',
    nameEn: 'Same store name',
    currency: 'YER',
  ),
  StoreCompany(
    id: 'not-authorized',
    nameAr: 'نطاق غير مخول',
    nameEn: 'Not authorized',
    currency: 'YER',
  ),
];

final _captureKey = GlobalKey();

Widget portal(Widget child, Locale locale) => MaterialApp(
  locale: locale,
  supportedLocales: const [Locale('ar'), Locale('en')],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  theme: AppTheme.light,
  home: RepaintBoundary(key: _captureKey, child: child),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Use the real app font metrics in every run, not only screenshot runs.
    for (final font in {
      'Cairo': 'assets/fonts/Cairo-Variable.ttf',
      'NotoSansArabic': 'assets/fonts/NotoSansArabic-Regular.ttf',
      'NotoSans': 'assets/fonts/NotoSans-Regular.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(font.key)..addFont(rootBundle.load(font.value))).load();
    }
  });
  testWidgets('anonymous sign-in never reads the company directory', (
    tester,
  ) async {
    var directoryReads = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_Anonymous.new),
          companiesProvider.overrideWith((ref) async {
            directoryReads++;
            return stores;
          }),
        ],
        child: portal(const SignInScreen(), const Locale('en')),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(directoryReads, 0);
    expect(find.text('Yemen fast'), findsWidgets);
    expect(find.text('AlABER'), findsNothing);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.text('Not authorized'), findsNothing);
    expect(find.text('Phone or email'), findsOneWidget);
    expect(find.text('Enter as customer (guest)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'customer never sees managed company selection even if directory provider has other companies',
    (tester) async {
      var directoryReads = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(_Customer.new),
            companiesProvider.overrideWith((ref) async {
              directoryReads++;
              return stores;
            }),
          ],
          child: portal(const SignInScreen(), const Locale('en')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(directoryReads, 0);
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(find.text('Not authorized'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'verified manager sees only authorized IDs and equal names do not collapse distinct companies',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(_Manager.new),
            companiesProvider.overrideWith((ref) async => stores),
          ],
          child: portal(const SignInScreen(), const Locale('en')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final field = tester.widget<DropdownButton<String>>(
        find.byType(DropdownButton<String>),
      );
      expect(field.items!.map((i) => i.value), [null, 'store-a', 'store-b']);
      expect(find.text('Not authorized'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final locale in [const Locale('ar'), const Locale('en')]) {
    testWidgets(
      'narrow sign-in is readable in ${locale.languageCode} without horizontal overflow',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [sessionProvider.overrideWith(_Anonymous.new)],
            child: portal(const SignInScreen(), locale),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          Directionality.of(tester.element(find.byType(Form))),
          locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(find.text('Yemen fast'), findsWidgets);
        expect(find.text('AlABER'), findsNothing);
        final output = Platform.environment['ALABER_LOGIN_SCREENSHOTS'];
        if (output != null) {
          await tester.runAsync(() async {
            final boundary =
                _captureKey.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 1.5);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await Directory(output).create(recursive: true);
            await File('$output/login-${locale.languageCode}-widget.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        expect(find.byType(TextFormField), findsNWidgets(2));
        expect(find.byType(DropdownButtonFormField<String>), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
