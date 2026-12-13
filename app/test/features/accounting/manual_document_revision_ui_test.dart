import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/accounting/default_chart_of_accounts.dart';
import 'package:app/features/accounting/payment_voucher.dart';
import 'package:app/features/accounting/document_inline_revision.dart';

/// جلسة مالك مساحة عمل — نفس نمط round5_routing_safety_test.dart.
class OwnerSession extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'owner',
    email: 'owner',
    isLocalAdmin: true,
    isLocalOnly: true,
  );
}

/// جلسة موظف محدود الصلاحيات — يجب أن يُرفض التعديل.
class StaffSession extends SessionController {
  @override
  Future<SessionUser?> build() async =>
      const SessionUser(id: 'staff', email: 'staff');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalDatabase db;
  late LocalEntityStore store;
  late PaymentVoucherService service;

  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    store.put(
      type: 'company',
      id: 'a',
      payload: {'id': 'a', 'local_only': true},
    );
    store.put(
      type: 'currency',
      id: 'YER',
      payload: {'code': 'YER', 'minor_unit': 0},
    );
    seedDefaultChart(store, companyId: 'a');
    service = PaymentVoucherService(store);
    final payee = '${service.payeeAccounts('a', 'YER').first['code']}';
    service.post(
      company: 'a',
      operationId: 'op-1',
      amountMinor: 5000,
      currency: 'YER',
      at: DateTime.utc(2026, 12, 1),
      actor: 'owner',
      payeeName: 'مورد أول',
      counterpartyAccountCode: payee,
    );
    service.post(
      company: 'a',
      operationId: 'op-2',
      amountMinor: 3000,
      currency: 'YER',
      at: DateTime.utc(2026, 12, 2),
      actor: 'owner',
      payeeName: 'مورد ثانٍ',
      counterpartyAccountCode: payee,
    );
  });

  Widget host({required List<dynamic> overrides}) => ProviderScope(
    overrides: [for (final o in overrides) o],
    child: MaterialApp(
      home: Scaffold(
        body: InlineDocumentRevision(
          store: store,
          kind: 'payment_voucher',
          company: 'a',
          rows: service.list('a'),
          onChanged: () {},
        ),
      ),
    ),
  );

  testWidgets('المالك: رقم المستند بين رمزي التنقل، والحفظ أبيض في السكون', (
    t,
  ) async {
    await t.pumpWidget(
      host(overrides: [sessionProvider.overrideWith(OwnerSession.new)]),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    // رقم المستند (PV-...) ظاهر بين رمزي التنقل
    expect(find.textContaining(RegExp(r'^\d+$')), findsOneWidget);
    expect(find.byTooltip('المستند التالي'), findsOneWidget);
    expect(find.byTooltip('المستند السابق'), findsOneWidget);
    // السكون: زر الحفظ معطّل (أبيض) — لا تعديلات معلقة
    final save = t.widget<FilledButton>(find.byKey(const Key('revision-save')));
    expect(save.onPressed, isNull, reason: 'الحفظ أبيض/معطل في السكون');
    // التنقل إلى التالي ثم السابق لا يفقد البيانات
    await t.tap(find.byTooltip('المستند التالي'));
    await t.pump();
    expect(find.textContaining(RegExp(r'^\d+$')), findsOneWidget);
    await t.tap(find.byTooltip('المستند السابق'));
    await t.pump();
    expect(find.textContaining(RegExp(r'^\d+$')), findsOneWidget);
  });

  testWidgets('المالك: تعديل معلق يجعل الحفظ أحمر ممكّناً ثم يحفظ ويرحّل', (
    t,
  ) async {
    await t.pumpWidget(
      host(overrides: [sessionProvider.overrideWith(OwnerSession.new)]),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    // عدّل المبلغ → الزر يصبح ممكّناً (أحمر: تعديلات معلقة)
    await t.enterText(find.byType(TextField).first, '7000');
    await t.pump();
    final save = t.widget<FilledButton>(find.byKey(const Key('revision-save')));
    expect(save.onPressed, isNotNull, reason: 'تعديل معلق يفعّل الحفظ (أحمر)');
    // احفظ → نجاح إعادة الترحيل: استدعاء مباشر لمعالج زر الحفظ (نفس
    // المسار الذي ينقره المستخدم) — إحداثيات النقر هشّة في بيئة الاختبار.
    t.widget<FilledButton>(find.byKey(const Key('revision-save'))).onPressed!();
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    // النتيجة الفعلية في المخزن: القديم حُذف منطقيًا والجديد بمعرّف r2
    // (rows[0] = op-2 — الأحدث بتاريخ 12-02)
    expect(store.get('payment_voucher', 'a:op-2'), isNull);
    expect(store.get('payment_voucher', 'a:op-2-r2'), isNotNull);
    expect(
      (store.get('payment_voucher', 'a:op-2-r2')?['amount_minor'] as num)
          .toInt(),
      7000,
    );
    // ختم «آخر تعديل» على سجل المستند الجديد
    final reposted = store.get('payment_voucher', 'a:op-2-r2')!;
    expect('${reposted['last_modified_at'] ?? ''}', isNotEmpty);
    expect('${reposted['last_modified_by'] ?? ''}', 'owner');
    // تدقيق قبل/بعد
    final audit = store.get('audit_event', 'revision:a:payment_voucher:op-2');
    expect(audit, isNotNull);
    expect(audit!['before']['amount_minor'], 3000);
    expect(audit['after']['amount_minor'], 7000);
  });

  testWidgets('الموظف محدود الصلاحيات: وضع التعديل يرفض التعديل', (t) async {
    await t.pumpWidget(
      host(overrides: [sessionProvider.overrideWith(StaffSession.new)]),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(
      find.text('التعديل متاح للمدير الرئيسي (مالك مساحة العمل) فقط.'),
      findsOneWidget,
      reason: 'بوابة الصلاحية تحجب وضع التعديل عن غير المخوّل',
    );
    expect(find.byKey(const Key('revision-save')), findsNothing);
  });
}
