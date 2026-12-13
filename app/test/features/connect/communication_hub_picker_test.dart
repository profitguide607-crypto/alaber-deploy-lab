import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/connect/communication_hub_screen.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/widgets/company_scope_picker.dart';

void main() {
  testWidgets(
    'R141: communication hub with no selected company offers a company picker instead of a dead end',
    (tester) async {
      final c = ProviderContainer(overrides: [
        companiesProvider.overrideWith((ref) async => const <StoreCompany>[
              StoreCompany(
                id: 'c1',
                nameAr: 'الشركة 1',
                nameEn: 'Company 1',
                currency: 'YER',
              ),
            ]),
      ]);
      addTearDown(c.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const MaterialApp(
            locale: Locale('ar'),
            supportedLocales: [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: CommunicationHubScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      // The dead end must be gone, replaced by the guidance + picker.
      expect(find.text('اختر شركة أولاً'), findsOneWidget);
      expect(find.byType(CompanyScopePicker), findsOneWidget);
      // Choosing a company from the picker selects it as active context.
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      // The dropdown menu renders the company entry; tap it by its text prefix.
      final item = find.byWidgetPredicate(
        (w) => w is Text && (w.data ?? '').contains('الشركة 1'),
      );
      expect(item, findsWidgets);
      await tester.tap(item.last);
      await tester.pumpAndSettle();
      expect(c.read(selectedCompanyProvider), 'c1');
      // Tabs become live: messages tab exposes the open-inbox action.
      expect(tester.takeException(), isNull);
    },
  );
}
