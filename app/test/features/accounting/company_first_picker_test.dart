import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/features/accounting/company_first_picker.dart';
import 'package:app/features/catalog/catalog_repository.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/widgets/company_scope_picker.dart';

void main() {
  testWidgets(
    'R142: accounting screens\u0027 "choose a company first" state offers a live picker that selects the company',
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
      expect(c.read(selectedCompanyProvider), isNull);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const MaterialApp(home: CompanyFirstPicker()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      // The guidance stays, and the picker is present — no dead end.
      expect(find.text('اختر شركة أولاً'), findsOneWidget);
      expect(find.byType(CompanyScopePicker), findsOneWidget);
      // Selecting a company sets the active context in place.
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      final item = find.byWidgetPredicate(
        (w) => w is Text && (w.data ?? '').contains('الشركة 1'),
      );
      expect(item, findsWidgets);
      await tester.tap(item.last);
      await tester.pumpAndSettle();
      expect(c.read(selectedCompanyProvider), 'c1');
      expect(tester.takeException(), isNull);
    },
  );
}
