import 'dart:async';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/widgets/save_feedback.dart';
import 'package:app/features/account/currency_settings_repository.dart';
import 'package:app/features/account/currency_catalog_repository.dart';
import 'package:app/features/account/currency_settings_screen.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Selection extends SelectedCompanyController {
  @override
  String? build() => 'a';
  void selectTest(String company) => state = company;
}

class _Session extends SessionController {
  @override
  Future<SessionUser?> build() async =>
      const SessionUser(id: 'presentation-only', email: 'ui@example.invalid');
}

void main() {
  Future<ProviderContainer> mount(
    WidgetTester tester, {
    double width = 1000,
  }) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late ProviderContainer container;
    final unavailable = Completer<LocalDatabase>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          selectedCompanyProvider.overrideWith(_Selection.new),
          currencyCatalogProvider.overrideWith(
            (ref) async => supportedCurrencies,
          ),
          sessionProvider.overrideWith(_Session.new),
          localDatabaseProvider.overrideWith((_) => unavailable.future),
          currencySettingsProvider.overrideWith(
            (ref, company) async => CurrencySettingsSnapshot(
              companyId: company,
              functionalCurrency: 'YER',
              rates: company == 'a'
                  ? [
                      ExchangeRate(
                        companyId: company,
                        currency: 'USD',
                        rate: const CurrencyRateValue(
                          numerator: 10,
                          denominator: 1,
                        ),
                        validFrom: DateTime.utc(2026, 1),
                        pending: false,
                      ),
                    ]
                  : [],
              fromLocal: true,
              status: 'local_only',
            ),
          ),
        ],
        child: Builder(
          builder: (context) {
            container = ProviderScope.containerOf(context);
            return const MaterialApp(home: CurrencySettingsScreen());
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Finder rateField(String code) => find.byWidgetPredicate(
    (w) =>
        w is TextField &&
        w.decoration?.labelText?.startsWith('$code —') == true,
  );
  Finder feedback(String text) =>
      find.ancestor(of: find.text(text), matching: find.byType(FilledButton));

  testWidgets('existing values start clean and unchanged save is disabled', (
    tester,
  ) async {
    await mount(tester);
    expect(tester.widget<TextField>(rateField('USD')).controller!.text, '10');
    final button = tester.widget<FilledButton>(feedback('حفظ USD'));
    expect(button.onPressed, isNull);
    expect(button.style!.backgroundColor!.resolve({}), Colors.white);
  });

  testWidgets('editing one rate marks only that save red; reverting is clean', (
    tester,
  ) async {
    await mount(tester);
    await tester.enterText(rateField('USD'), '11');
    await tester.pump();
    final button = tester.widget<FilledButton>(feedback('حفظ USD'));
    expect(button.onPressed, isNotNull);
    expect(button.style!.backgroundColor!.resolve({}), Colors.red.shade700);
    expect(tester.widget<FilledButton>(feedback('حفظ SAR')).onPressed, isNull);
    await tester.enterText(rateField('USD'), '10');
    await tester.pump();
    expect(tester.widget<FilledButton>(feedback('حفظ USD')).onPressed, isNull);
  });

  testWidgets('switching company cannot retain a previous exchange rate', (
    tester,
  ) async {
    final container = await mount(tester);
    await tester.enterText(rateField('USD'), '777');
    (container.read(selectedCompanyProvider.notifier) as _Selection).selectTest(
      'b',
    );
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(rateField('USD')).controller!.text, '');
    expect(tester.widget<FilledButton>(feedback('حفظ USD')).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid input cannot reach repository or report green success', (
    tester,
  ) async {
    await mount(tester);
    await tester.enterText(rateField('USD'), 'not-a-rate');
    await tester.pump();
    await tester.ensureVisible(feedback('حفظ USD'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(feedback('حفظ USD'));
    await tester.pumpAndSettle();
    await tester.tap(feedback('حفظ USD'));
    await tester.pump();
    expect(
      find.text('أدخل معدلًا موجبًا صحيحًا حتى 6 منازل عشرية.'),
      findsOneWidget,
    );
    expect(find.text('Saved'), findsNothing);
    expect(
      tester
          .widget<SaveFeedbackButton>(
            find.ancestor(
              of: find.text('حفظ USD'),
              matching: find.byType(SaveFeedbackButton),
            ),
          )
          .controller
          .phase,
      SavePhase.dirty,
    );
  });

  testWidgets(
    'unsaved rate blocks functional-currency save before any repository call',
    (tester) async {
      await mount(tester);
      await tester.enterText(rateField('USD'), '11');
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SAR — ريال سعودي').last);
      await tester.pumpAndSettle();
      await tester.tap(feedback('حفظ العملة الوظيفية'));
      await tester.pump();
      expect(
        find.text(
          'احفظ أو راجع تعديلات المعدلات أولًا قبل تغيير العملة الوظيفية.',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<FilledButton>(feedback('حفظ USD')).onPressed,
        isNull,
      );
    },
  );

  testWidgets('rate controls fit a narrow screen without overflow', (
    tester,
  ) async {
    await mount(tester, width: 375);
    expect(tester.takeException(), isNull);
    await tester.enterText(rateField('USD'), '11');
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
