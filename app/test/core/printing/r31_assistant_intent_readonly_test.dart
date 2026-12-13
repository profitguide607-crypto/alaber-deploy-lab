import 'package:flutter_test/flutter_test.dart';
import 'package:app/modules/assistant/domain/assistant_intent.dart';
import 'package:app/modules/assistant/domain/assistant_contracts.dart';
import 'package:app/modules/assistant/application/local_assistant_engine.dart';

class _PersonalPort implements AssistantReadPort {
  _PersonalPort(this.owner);
  final String owner;
  @override
  Future<List<AssistantRecord>> search(
    AssistantScope scope,
    String query,
    int limit,
  ) async => [
    AssistantRecord(
      id: 'personal:statement:bound',
      company: scope.company,
      user: owner,
      kind: AssistantRecordKind.personal,
      approved: true,
      title: 'Private evidence',
      text: 'Read-only source',
    ),
  ];
}

void main() {
  final cases = <String, AssistantIntent>{
    'كشف حسابي': AssistantIntent.statement,
    'my balance': AssistantIntent.statement,
    'السلة': AssistantIntent.cart,
    'طلباتي': AssistantIntent.orders,
    'أرقام الحسابات والدفع': AssistantIntent.payment,
    'سعر التوصيل': AssistantIntent.delivery,
    'الموافقات': AssistantIntent.approval,
    'العروض والخصم': AssistantIntent.offers,
    'أريد منتج': AssistantIntent.product,
    'تواصل مع مسؤول': AssistantIntent.handoff,
  };
  for (final entry in cases.entries) {
    test('intent ${entry.value.name}: ${entry.key}', () {
      expect(assistantIntent(entry.key), entry.value);
    });
  }
  for (final intent in AssistantIntent.values) {
    test('no permissions means no executable route: ${intent.name}', () {
      expect(assistantActionRoute(intent, {}), isNull);
    });
  }
  test('approval route needs both permissions and opens existing screen', () {
    expect(
      assistantActionRoute(AssistantIntent.approval, {'orders:write'}),
      isNull,
    );
    expect(
      assistantActionRoute(AssistantIntent.approval, {
        'orders:write',
        'screen:approvals',
      }),
      '/admin/order-approvals',
    );
  });
  for (final agent in AssistantAgent.values) {
    test('persona ${agent.name} cannot read another user statement', () async {
      final scope = AssistantScope(
        user: 'self',
        company: 'scope',
        warehouse: null,
        permissions: {'orders:read', 'catalog:read', 'reports:read'},
      );
      final answer = await LocalAssistantEngine(
        read: _PersonalPort('another'),
        isCurrent: (_) => true,
      ).answer(scope, 'كشف حسابي', agent: agent);
      expect(answer.sources, isEmpty);
      expect(answer.private, isFalse);
    });
  }
  test(
    'own statement remains private, and missing permission denies it',
    () async {
      for (final allowed in [false, true]) {
        final scope = AssistantScope(
          user: 'self',
          company: 'scope',
          warehouse: null,
          permissions: allowed ? {'orders:read'} : {},
        );
        final answer = await LocalAssistantEngine(
          read: _PersonalPort('self'),
          isCurrent: (_) => true,
        ).answer(scope, 'كشف حسابي');
        expect(answer.sources.isNotEmpty, allowed);
        expect(answer.private, allowed);
      }
    },
  );
}
