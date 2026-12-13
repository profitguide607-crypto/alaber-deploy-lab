import 'dart:async';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/shipping/delivery_categories.dart';
import 'package:app/features/shipping/delivery_categories_repository.dart';
import 'package:app/features/shipping/delivery_categories_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Presentation-only fake. No sqlite connection or database records are created.
class _NoDatabase implements LocalDatabase {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('no_database_access_permitted');
}

class _Selection extends SelectedCompanyController {
  @override
  String? build() => 'a';
  void selectTest(String company) => state = company;
}

class _Session extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'fake-manager',
    email: 'ui@example.invalid',
    companyRoles: {
      'a': CompanyRoleScope(
        permissions: ['companies:manage', 'screen:shipping'],
      ),
    },
  );
}

const _category = DeliveryCategory(
  id: 'existing-ui-only',
  nameAr: 'Existing presentation row',
  feeMinor: 25,
  currency: 'YER',
  revision: 3,
  serviceVariantId: 'service',
  revenueAccountId: 'revenue',
);

class _Repo extends DeliveryCategoriesRepository {
  _Repo(super.ref);
  final completion = Completer<void>();
  int submissions = 0;
  @override
  bool local(String company) => false;
  @override
  List<Map<String, dynamic>> pending(String company) => [];
  @override
  bool allowed(String company, {bool admin = false}) => false;
  @override
  Future<Map<String, dynamic>> options(String company) async => {
    'variants': [
      {'id': 'service', 'sku': 'existing', 'name': 'Service'},
    ],
    'accounts': [
      {'id': 'revenue', 'code': 'existing', 'name_ar': 'Revenue'},
    ],
    'currencies': [
      {'code': 'YER', 'minor_unit': 0},
    ],
  };
  @override
  Future<void> save(
    String company, {
    String? id,
    required Map<String, dynamic> input,
  }) {
    submissions++;
    return completion.future;
  }
}

void main() {
  late _Repo repo;
  late ProviderContainer container;
  Future<void> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1100, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          selectedCompanyProvider.overrideWith(_Selection.new),
          sessionProvider.overrideWith(_Session.new),
          localDatabaseProvider.overrideWith((_) async => _NoDatabase()),
          deliveryCategoriesRepositoryProvider.overrideWith(
            (ref) => repo = _Repo(ref),
          ),
          approvedDeliveryCategoriesProvider.overrideWith(
            (ref, key) async => [_category],
          ),
        ],
        child: Builder(
          builder: (context) {
            container = ProviderScope.containerOf(context);
            return const MaterialApp(home: DeliveryCategoriesScreen());
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('تعديل الفئة وربط حسابها'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'cloud editor remains open while awaiting the original acknowledgement',
    (tester) async {
      await mount(tester);
      await tester.tap(find.text('حفظ بالمراجعة الحالية'));
      await tester.pump();
      expect(repo.submissions, 1);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('جارٍ انتظار تأكيد الخادم…'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'إلغاء'))
            .onPressed,
        isNull,
      );
      repo.completion.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.text('تم الحفظ — تأكيد فئة التوصيل من الخادم'),
        findsOneWidget,
      );
      expect(repo.submissions, 1);
    },
  );

  testWidgets(
    'uncertain outcome preserves fields and blocks a new submit key',
    (tester) async {
      await mount(tester);
      await tester.tap(find.text('حفظ بالمراجعة الحالية'));
      await tester.pump();
      repo.completion.completeError(
        StateError('simulated_uncertain_transport'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining('لم يثبت اكتمال الحفظ'), findsOneWidget);
      expect(find.text('تم الحفظ — تأكيد فئة التوصيل من الخادم'), findsNothing);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(find.text('Existing presentation row'), findsWidgets);
      await tester.tap(find.text('العودة لمراجعة الطلب بنفس المفتاح'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(repo.submissions, 1);
    },
  );

  testWidgets(
    'company switch before submit cannot write the previous company',
    (tester) async {
      await mount(tester);
      (container.read(selectedCompanyProvider.notifier) as _Selection)
          .selectTest('b');
      await tester.pump();
      await tester.tap(find.text('حفظ بالمراجعة الحالية'));
      await tester.pump();
      expect(repo.submissions, 0);
      expect(
        find.text('تغير سياق الشركة أو الجلسة؛ أغلق النافذة وراجع السياق.'),
        findsOneWidget,
      );
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
    },
  );
}
