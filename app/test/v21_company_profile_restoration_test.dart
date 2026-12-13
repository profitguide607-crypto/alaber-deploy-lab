import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/features/account/company_profile_screen.dart';
import 'package:app/features/account/company_profile_repository.dart';
import 'package:app/features/catalog/catalog_repository.dart';

void main() {
  testWidgets('company profile initializes Restorable controllers only after restoration registration', (tester) async {
    final container = ProviderContainer(overrides: [
      companiesProvider.overrideWith((ref) async => const [StoreCompany(id:'a',nameAr:'شركة',nameEn:'Company',currency:'YER')]),
      companyProfileProvider('a').overrideWith((ref) async => {'name_ar':'شركة','name_en':'Company'}),
    ]);
    addTearDown(container.dispose);
    container.read(selectedCompanyProvider.notifier).select('a');
    await tester.pumpWidget(UncontrolledProviderScope(container:container,child: const MaterialApp(
      restorationScopeId:'test-app',locale:Locale('ar'),supportedLocales:[Locale('ar'),Locale('en')],
      localizationsDelegates:[GlobalMaterialLocalizations.delegate,GlobalWidgetsLocalizations.delegate,GlobalCupertinoLocalizations.delegate],
      home:CompanyProfileScreen())));
    await tester.pumpAndSettle();
    expect(tester.takeException(),isNull);
    expect(find.byType(TextFormField),findsWidgets);
    await tester.restartAndRestore();await tester.pumpAndSettle();
    expect(tester.takeException(),isNull);
  });
}
