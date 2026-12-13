import 'dart:async';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/company/company_categories_repository.dart';
import 'package:app/features/company/company_categories_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// A provider-boundary sentinel, not a SQLite connection or parallel database.
class _NoDatabase implements LocalDatabase {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('no_database_io_allowed');
}

class _Selection extends SelectedCompanyController {
  @override
  String? build() => 'A';
  void change(String value) => state = value;
}

class _Session extends SessionController {
  @override
  Future<SessionUser?> build() async =>
      const SessionUser(id: 'display', email: 'ui@example.invalid');
  void replace() => state = const AsyncData(
    SessionUser(id: 'other-display', email: 'other@example.invalid'),
  );
}

CompanyCategorySnapshot snapshot(String company, {bool writable = false}) =>
    CompanyCategorySnapshot(
      company: company,
      rows: [
        {
          'id': 'display-$company',
          'name_ar': 'Category-$company',
          '_company': company,
        },
      ],
      writable: writable,
    );

void main() {
  Future<ProviderContainer> mount(
    WidgetTester tester, {
    Future<CompanyCategorySnapshot> Function(String)? loader,
  }) async {
    final container = ProviderContainer(
      overrides: [
        selectedCompanyProvider.overrideWith(_Selection.new),
        sessionProvider.overrideWith(_Session.new),
        localDatabaseProvider.overrideWith((_) async => _NoDatabase()),
        companyCategorySnapshotProvider.overrideWith((ref, company) {
          ref.watch(sessionProvider);
          ref.watch(localDatabaseProvider);
          return loader?.call(company) ?? Future.value(snapshot(company));
        }),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionProvider.future);
    await container.read(localDatabaseProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: CompanyCategoriesScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    return container;
  }

  testWidgets(
    'initial read does not become stale just because providers load',
    (tester) async {
      await mount(tester);
      expect(find.text('Category-A'), findsOneWidget);
      expect(find.textContaining('أعد فتح الشاشة'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('cloud projection offers no local editing or deletion', (
    tester,
  ) async {
    await mount(tester);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    for (final button in tester.widgetList<IconButton>(
      find.byType(IconButton),
    )) {
      expect(button.onPressed, isNull);
    }
    expect(find.textContaining('لا سلطة تعديل محلية مفترضة'), findsOneWidget);
  });
  testWidgets('company switch hides previously displayed category rows', (
    tester,
  ) async {
    final c = await mount(tester);
    (c.read(selectedCompanyProvider.notifier) as _Selection).change('B');
    await tester.pump();
    expect(find.text('Category-A'), findsNothing);
    expect(find.textContaining('تغيرت الشركة'), findsOneWidget);
  });
  testWidgets('session replacement hides previously displayed rows', (
    tester,
  ) async {
    final c = await mount(tester);
    (c.read(sessionProvider.notifier) as _Session).replace();
    await tester.pump();
    expect(find.text('Category-A'), findsNothing);
    expect(find.textContaining('تغيرت الجلسة'), findsOneWidget);
  });
  testWidgets(
    'workspace replacement hides previous results without opening SQLite',
    (tester) async {
      final c = await mount(tester);
      c.invalidate(localDatabaseProvider);
      await c.read(localDatabaseProvider.future);
      await tester.pump();
      await tester.pump();
      expect(find.text('Category-A'), findsNothing);
      expect(find.textContaining('تغيرت مساحة العمل'), findsOneWidget);
    },
  );
  testWidgets('late old-company result never replaces current company', (
    tester,
  ) async {
    final a = Completer<CompanyCategorySnapshot>();
    final c = await mount(
      tester,
      loader: (company) =>
          company == 'A' ? a.future : Future.value(snapshot(company)),
    );
    (c.read(selectedCompanyProvider.notifier) as _Selection).change('B');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Category-B'), findsOneWidget);
    a.complete(snapshot('A'));
    await tester.pump();
    expect(find.text('Category-A'), findsNothing);
    expect(find.text('Category-B'), findsOneWidget);
  });
  test('detached snapshot cannot authorize persistence in another context', () async {
    final c = ProviderContainer(
      overrides: [
        selectedCompanyProvider.overrideWith(_Selection.new),
        sessionProvider.overrideWith(_Session.new),
        localDatabaseProvider.overrideWith((_) async => _NoDatabase()),
      ],
    );
    addTearDown(c.dispose);
    await c.read(sessionProvider.future);
    await c.read(localDatabaseProvider.future);
    // Rejected before any store/transaction access. Sentinel throws on any IO.
    await expectLater(
      c
          .read(companyCategoriesRepositoryProvider)
          .save(snapshot('A', writable: true), name: 'Not persisted'),
      throwsStateError,
    );
  });
}
