import 'package:app/features/customers/customer_admin_engine.dart';
import 'package:app/core/database/local_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late LocalDatabase db;
  late CustomerAdminEngine engine;

  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    addTearDown(db.close);
    engine = CustomerAdminEngine(db);
  });

  test('new registration lands as pending approval, never a user account', () {
    final row = engine.submitRegistration(
        companyId: 'c1', name: 'عميل أول', phone: '0777123456');
    expect(row['state'], 'pending');
    expect(row['tier'], 'visitor');
    expect(engine.page(companyId: 'c1', state: 'pending').total, 1);
    expect(engine.page(companyId: 'c1', state: 'approved').total, 0);
  });

  test('tenant isolation: company c2 cannot see or decide c1 submissions', () {
    final a = engine.submitRegistration(
        companyId: 'c1', name: 'أ', phone: '0777000001');
    expect(() => engine.approve(submissionId: a['id'] as String, companyId: 'c2'),
        throwsA(isA<StateError>()));
    expect(() => engine.reject(submissionId: a['id'] as String, companyId: 'c2'),
        throwsA(isA<StateError>()));
    expect(engine.page(companyId: 'c2').total, 0);
    expect(engine.page(companyId: 'c1').total, 1);
  });

  test('approve then upgrade tier updates credit and logs', () {
    final a = engine.submitRegistration(
        companyId: 'c1', name: 'ب', phone: '0777000002');
    final approved = engine.approve(
        submissionId: a['id'] as String,
        companyId: 'c1',
        tier: 'regular',
        creditLimit: 5000,
        decidedBy: 'owner-1');
    expect(approved['state'], 'approved');
    expect(approved['tier'], 'regular');
    final up = engine.upgradeTier(
        submissionId: a['id'] as String,
        companyId: 'c1',
        tier: 'vip',
        creditLimit: 20000,
        decidedBy: 'owner-1');
    expect(up['tier'], 'vip');
    final rep = engine.report('c1');
    expect(rep['by_state']['approved'], 1);
    expect(rep['approved_credit_total'], 20000);
    expect(rep['by_tier']['vip'], 1);
    final log = engine.visitorLog(companyId: 'c1');
    expect(log.total, greaterThanOrEqualTo(3));
    expect(log.rows.first['action'], 'tier:vip');
  });

  test('reject records reason and keeps history', () {
    final a = engine.submitRegistration(
        companyId: 'c1', name: 'ج', phone: '0777000003');
    engine.reject(submissionId: a['id'] as String, companyId: 'c1',
        reason: 'هاتف مكرر', decidedBy: 'owner-1');
    final row = engine.page(companyId: 'c1', state: 'rejected').rows.first;
    expect(row['reject_reason'], 'هاتف مكرر');
  });

  test('pagination scales: 120 customers -> 3 pages of 50', () {
    for (var i = 0; i < 120; i++) {
      engine.submitRegistration(
          companyId: 'c1',
          name: 'عميل $i',
          phone: '07771${i.toString().padLeft(5, '0')}');
    }
    final p0 = engine.page(companyId: 'c1', pageSize: 50);
    expect(p0.total, 120);
    expect(p0.rows.length, 50);
    expect(p0.hasMore, true);
    final p2 = engine.page(companyId: 'c1', page: 2, pageSize: 50);
    expect(p2.rows.length, 20);
    expect(p2.hasMore, false);
  });

  test('invalid tier rejected', () {
    final a = engine.submitRegistration(
        companyId: 'c1', name: 'د', phone: '0777000004');
    expect(
        () => engine.approve(
            submissionId: a['id'] as String, companyId: 'c1', tier: 'gold'),
        throwsA(isA<FormatException>()));
  });
}
