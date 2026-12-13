import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/account/native_identity_import_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/native_definition_test_support.dart';
import '../../core/workspace_scope_test_support.dart';

class NativeDefinitionWidgetHarness {
  NativeDefinitionWidgetHarness(this.x, {this.permissions = false});
  final NativeDefinitionFixture x;
  final bool permissions;
  Future<void> show(WidgetTester tester, {String language = 'ar'}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: x.native.container,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: Locale(language),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: NativeIdentityImportAction(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(
        Key(permissions ? 'native-permission-mode' : 'native-definition-mode'),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> wait(WidgetTester tester, bool Function() ready) async {
    for (var i = 0; i < 40 && !ready(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(ready(), true);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    await tester.enterText(
      find.byKey(const Key('native-definition-code-$localScopeCompany')),
      'OWNER-CODE',
    );
    final inventory = find.byKey(
      const Key('native-definition-inventory-$localScopeWarehouse'),
    );
    await tester.ensureVisible(inventory);
    await tester.tap(inventory);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('1310').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('native-identity-password')),
    );
    await tester.enterText(
      find.byKey(const Key('native-identity-password')),
      scopePassword,
    );
    await tester.ensureVisible(find.byKey(const Key('native-identity-open')));
    await tester.tap(find.byKey(const Key('native-identity-open')));
    await tester.pump();
    await wait(tester, () => find.byType(AlertDialog).evaluate().isNotEmpty);
  }
}
