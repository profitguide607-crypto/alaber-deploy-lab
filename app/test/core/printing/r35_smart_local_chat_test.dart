import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/local_entity_store.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/modules/messaging/infrastructure/local_messaging.dart';
import 'package:app/modules/messaging/domain/messaging_models.dart';
import 'package:app/modules/assistant/chat_engine/domain/local_store_knowledge.dart';
import 'package:app/modules/assistant/chat_engine/presentation/chat_engine_view.dart';

import 'r34_chat_engine_widget_test.dart' show EngineFixture;

// Isolated chat-only fixture, not a live workspace or a commercial transaction.
void main() {
  late LocalDatabase db;
  late LocalEntityStore store;
  late LocalMessaging owner, customer;
  bool current = true;
  Future<T> write<T>(Future<T> Function() work) async => work();
  setUp(() {
    current = true;
    db = LocalDatabase.inMemoryForTest(sqlite3.openInMemory());
    store = LocalEntityStore(db);
    for (final person in [
      const SessionUser(
        id: 'owner',
        email: '',
        isLocalAdmin: true,
        isLocalOnly: true,
      ),
      const SessionUser(
        id: 'customer',
        email: '',
        companyRoles: {
          'a': CompanyRoleScope(
            permissions: ['catalog:read', 'screen:chat', 'screen:assistant'],
          ),
        },
      ),
      const SessionUser(
        id: 'other',
        email: '',
        companyRoles: {
          'a': CompanyRoleScope(
            permissions: ['catalog:read', 'screen:chat', 'screen:assistant'],
          ),
        },
      ),
    ]) {
      store.put(type: 'session_user', id: person.id, payload: person.toJson());
    }
    owner = LocalMessaging(store, 'owner', 'a', () => current, write);
    customer = LocalMessaging(store, 'customer', 'a', () => current, write);
  });
  tearDown(() => db.close());

  test(
    'FAQ refuses invented availability, discounts, and payment confirmation',
    () {
      for (final q in ['بكم', 'متوفر', 'خصم', 'دفعت', 'الشحن']) {
        final answer = localStoreAnswer({}, q);
        expect(answer['payment_confirmed'], false);
        expect(answer['reserved'], false);
        expect(answer['requires_explicit_checkout'], true);
      }
      expect(localStoreAnswer({}, 'متوفر')['answer'], contains('غير مؤكد'));
      expect(
        localStoreAnswer({}, 'خصم')['answer'],
        contains('لا يوجد خصم مؤكد'),
      );
      expect(localStoreAnswer({}, 'الشحن')['answer'], contains('غير محدد'));
    },
  );
  test(
    'knowledge save is manager-only, shape-validated, and tenant-scoped',
    () async {
      await expectLater(
        customer.engine('knowledge', method: 'PUT', data: {'hours': 'لا'}),
        throwsStateError,
      );
      await expectLater(
        owner.engine(
          'knowledge',
          method: 'PUT',
          data: {'paymentMethods': 'wrong'},
        ),
        throwsStateError,
      );
      await expectLater(
        owner.engine('knowledge', method: 'PUT', data: {'unknown': 'wrong'}),
        throwsStateError,
      );
      await owner.engine(
        'knowledge',
        method: 'PUT',
        data: {
          'hours': 'ساعات مراجعة',
          'paymentMethods': ['وسيلة منشورة'],
        },
      );
      expect(
        (await customer.engine('faq', data: {'query': 'الدوام'}))['answer'],
        contains('ساعات مراجعة'),
      );
      final secondCompany = LocalMessaging(
        store,
        'owner',
        'b',
        () => current,
        write,
      );
      expect(await secondCompany.engine('knowledge'), isEmpty);
    },
  );
  test(
    'personal assistant room is reused and replies are archived idempotently',
    () async {
      final id = (await customer.engine('assistant-room'))['id'] as String;
      expect((await customer.engine('assistant-room'))['id'], id);
      expect((await customer.rooms()).single.kind, 'assistant');
      final first = await customer.engine(
        '$id/ask',
        method: 'POST',
        data: {'text': 'طرق الدفع', 'nonce': 'once'},
      );
      final retry = await customer.engine(
        '$id/ask',
        method: 'POST',
        data: {'text': 'طرق الدفع', 'nonce': 'once'},
      );
      expect(retry['answer'], first['answer']);
      expect(retry['replayed'], true);
      final rows = await customer.engine('$id/history') as List;
      expect(rows, hasLength(2));
      expect(rows.last['sender_type'], 'assistant');
      expect(rows.last['is_archived'], true);
      expect(rows.last['status'], 'sent');
      await expectLater(
        customer.engine('$id/ask', data: {'text': 'مختلف', 'nonce': 'once'}),
        throwsStateError,
      );
      await expectLater(owner.engine('$id/history'), throwsStateError);
      await expectLater(
        customer.engine('$id/messages/${rows.first['id']}', method: 'DELETE'),
        throwsStateError,
      );
      expect(await customer.engine('$id/history'), hasLength(2));
    },
  );
  test(
    'suggestions do not write or send and never leak across a changed session',
    () async {
      final id = (await customer.engine('assistant-room'))['id'] as String;
      final before = store.listScoped('message_text', 'a').length;
      final replies = await customer.engine('$id/smart-replies');
      expect(replies['auto_send'], false);
      expect(replies['replies'], hasLength(3));
      expect(store.listScoped('message_text', 'a').length, before);
      current = false;
      await expectLater(customer.engine('$id/smart-replies'), throwsStateError);
      await expectLater(customer.engine('assistant-room'), throwsStateError);
    },
  );
  test(
    'fresh store knowledge is used for subsequent assistant answers',
    () async {
      final id = (await customer.engine('assistant-room'))['id'] as String;
      await owner.engine(
        'knowledge',
        method: 'PUT',
        data: {'hours': 'الساعات الأولى'},
      );
      expect(
        (await customer.engine(
          '$id/ask',
          data: {'text': 'الدوام', 'nonce': 'first'},
        ))['answer'],
        contains('الساعات الأولى'),
      );
      await owner.engine(
        'knowledge',
        method: 'PUT',
        data: {'hours': 'الساعات الجديدة'},
      );
      expect(
        (await customer.engine(
          '$id/ask',
          data: {'text': 'الدوام', 'nonce': 'second'},
        ))['answer'],
        contains('الساعات الجديدة'),
      );
      expect(
        (await customer.engine('$id/history') as List)[1]['body'],
        contains('الساعات الأولى'),
      );
    },
  );
  test(
    'local group member controls preserve history and require consent',
    () async {
      final id = await owner.create('Group test', 'group', ['customer']);
      await expectLater(
        owner.engine(
          '$id/group',
          method: 'POST',
          data: {'user': 'customer', 'action': 'moderator'},
        ),
        throwsStateError,
      );
      await customer.accept(id);
      await customer.send(id, 'سجل محفوظ', 'group-only');
      await owner.engine(
        '$id/group',
        method: 'POST',
        data: {'user': 'customer', 'action': 'moderator'},
      );
      final members = await owner.engine('$id/members') as List;
      expect(
        members.firstWhere((m) => m['id'] == 'customer')['role'],
        'moderator',
      );
      await owner.engine(
        '$id/group',
        method: 'POST',
        data: {'user': 'customer', 'action': 'remove'},
      );
      await expectLater(customer.messages(id), throwsStateError);
      expect(await owner.messages(id), hasLength(1));
      await owner.engine(
        '$id/group',
        method: 'POST',
        data: {'user': 'customer', 'action': 'invite'},
      );
      await customer.accept(id);
      expect(await customer.messages(id), isEmpty);
    },
  );
  test(
    'room history follows committed sequence even if the clock moves back',
    () async {
      final id = await owner.create('محادثة اختبار', 'group', ['customer']);
      await customer.accept(id);
      await owner.send(id, 'الأولى', 'first');
      await customer.send(id, 'الثانية', 'second');
      await customer.send(id, 'الثانية', 'second');
      final records = store.listScoped('message_text', 'a');
      expect(records, hasLength(2));
      for (final row in records) {
        store.put(
          type: 'message_text',
          id: row['id'] as String,
          scope: 'a',
          payload: {
            ...row,
            'created_at': row['seq'] == 1
                ? '2026-11-19T12:00:00Z'
                : '2026-11-19T11:59:59Z',
          },
        );
      }
      expect((await owner.messages(id)).map((m) => m.body), [
        'الأولى',
        'الثانية',
      ]);
      expect((await customer.messages(id)).map((m) => m.body), [
        'الأولى',
        'الثانية',
      ]);
    },
  );

  test(
    'assistant history stays hidden after assistant permission is revoked',
    () async {
      final id = (await customer.engine('assistant-room'))['id'] as String;
      await customer.engine(
        '$id/ask',
        method: 'POST',
        data: {'text': 'الدوام', 'nonce': 'private'},
      );
      expect((await customer.rooms()).single.id, id);
      final restricted = const SessionUser(
        id: 'customer',
        email: '',
        companyRoles: {
          'a': CompanyRoleScope(permissions: ['catalog:read', 'screen:chat']),
        },
      );
      store.put(
        type: 'session_user',
        id: restricted.id,
        payload: restricted.toJson(),
      );
      await expectLater(customer.engine('$id/history'), throwsStateError);
      expect(await customer.rooms(), isEmpty);
      expect(store.listScoped('message_text', 'a'), hasLength(2));
    },
  );

  testWidgets(
    'LOCAL composer retains the draft and retries a saved message once',
    (tester) async {
      final id = await owner.create('محادثة اختبار', 'group', ['customer']);
      await customer.accept(id);
      final port = _LostAcknowledgement(
        store,
        'owner',
        'a',
        () => current,
        write,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ChatEngineView(
            repo: port,
            room: ChatRoom(id, 'محادثة اختبار', 'group', 'active'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final composer = find.byType(TextField).last;
      final send = find.byTooltip('إرسال الرسالة');
      const sample = 'رسالة فحص محلي';
      expect(find.byTooltip('إرفاق صورة أو PDF'), findsNothing);
      await tester.enterText(composer, sample);
      expect(store.listScoped('message_text', 'a'), isEmpty);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(composer).controller!.text, sample);
      expect(find.textContaining('أعد المحاولة'), findsOneWidget);
      expect(store.listScoped('message_text', 'a'), hasLength(1));
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(port.nonces, hasLength(2));
      expect(port.nonces.first, port.nonces.last);
      expect(tester.widget<TextField>(composer).controller!.text, isEmpty);
      expect(find.text(sample), findsOneWidget);
      expect(find.textContaining('على هذا الجهاز فقط'), findsOneWidget);
      expect(find.byIcon(Icons.done_all), findsNothing);
      expect((await customer.messages(id)).single.body, sample);
      final otherCompany = LocalMessaging(
        store,
        'owner',
        'b',
        () => current,
        write,
      );
      await expectLater(otherCompany.messages(id), throwsStateError);
      expect(store.listScoped('message_text', 'a'), hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('smart reply chip fills composer but does not send', (
    tester,
  ) async {
    final repo = SmartFixture();
    await tester.pumpWidget(
      MaterialApp(
        home: ChatEngineView(
          repo: repo,
          room: const ChatRoom('room', 'خدمة العملاء', 'support', 'active'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('اقتراح للمراجعة'));
    await tester.pump();
    expect(find.widgetWithText(TextField, 'اقتراح للمراجعة'), findsOneWidget);
    expect(repo.records, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _LostAcknowledgement extends LocalMessaging {
  _LostAcknowledgement(
    super.store,
    super.user,
    super.company,
    super.current,
    super.write,
  );
  final nonces = <String>[];
  @override
  Future<void> send(
    String id,
    String body,
    String nonce, {
    Map<String, dynamic> extra = const {},
  }) async {
    nonces.add(nonce);
    await super.send(id, body, nonce, extra: extra);
    if (nonces.length == 1) throw StateError('fixture_lost_acknowledgement');
  }
}

class SmartFixture extends EngineFixture {
  @override
  Future<dynamic> engine(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? data,
  }) {
    if (path.endsWith('/smart-replies')) {
      return Future.value({
        'replies': ['اقتراح للمراجعة'],
        'auto_send': false,
      });
    }
    return super.engine(path, method: method, data: data);
  }
}
