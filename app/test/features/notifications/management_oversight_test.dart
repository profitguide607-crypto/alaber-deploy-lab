import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/notifications/management_oversight.dart';

void main() {
  late LocalDatabase db;
  late LocalEntityStore store;

  setUp(() {
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    for (final u in [
      {'id': 'owner-1', 'is_workspace_owner': true},
      {'id': 'owner-2', 'is_workspace_owner': 1},
      {'id': 'staff-1', 'is_workspace_owner': 0},
    ]) {
      store.put(type: 'session_user', id: '${u['id']}', payload: u);
    }
  });

  OversightEvent event({String stage = 'approved', String actor = 'owner-1'}) =>
      OversightEvent(
        kind: 'order-status',
        companyId: 'c-1',
        entityId: 'o-1',
        titleAr: 'تم اعتماد الطلب',
        titleEn: 'Order approved',
        bodyAr: 'الطلب ORD-1: تم اعتماد الطلب',
        bodyEn: 'Order ORD-1: Order approved',
        actionPath: '/orders/o-1',
        actorId: actor,
        actorName: 'المدير الرئيسي',
        orderNumber: 'ORD-1',
        customerName: 'عميل',
        stage: stage,
      );

  test('كل الملاك يتلقون إشعار الرقابة حتى لو كان المنفّذ مالكًا', () {
    putOversightNotifications(store, event());
    for (final owner in ['owner-1', 'owner-2']) {
      final row = store.get(
        'notification',
        'c-1:oversight:order-status:o-1:approved:$owner',
      );
      expect(row, isNotNull, reason: 'owner $owner must be notified');
      expect(row!['recipient_id'], owner);
      expect(row['type'], 'management_oversight');
      expect(row['actor_id'], 'owner-1');
      expect(row['actor_name'], 'المدير الرئيسي');
      expect(row['order_number'], 'ORD-1');
      expect(row['stage'], 'approved');
      expect(row['status'], 'unread');
    }
    expect(
      store.get(
        'notification',
        'c-1:oversight:order-status:o-1:approved:staff-1',
      ),
      isNull,
      reason: 'non-owner staff must not receive oversight notices',
    );
  });

  test('إعادة المحاولة لا تكرر الإشعار، ومرحلة جديدة تُنشئ إشعارًا جديدًا', () {
    putOversightNotifications(store, event());
    putOversightNotifications(store, event()); // retry: identical id
    putOversightNotifications(store, event(stage: 'shipped'));
    final rows = store
        .list('notification')
        .where((r) => '${r['id']}'.contains(':o-1:'))
        .toList();
    expect(rows.length, 4, reason: '2 stages x 2 owners');
    final keys = rows.map((r) => '${r['id']}').toSet();
    expect(keys.length, 4, reason: 'identical retry never duplicates');
  });
}
