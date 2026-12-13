import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/authorization/access_registry.dart';
import 'package:app/core/authorization/permission_policy.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/customers/customer_membership_repository.dart';
import 'package:app/modules/assistant/domain/assistant_context.dart';
import 'package:app/modules/assistant/domain/assistant_contracts.dart';
import 'package:app/modules/assistant/domain/assistant_intent.dart';
import 'package:app/modules/assistant/domain/assistant_order_guidance.dart';
import 'package:app/modules/assistant/presentation/assistant_avatar.dart';
import 'package:app/modules/assistant/presentation/order_assistant_guidance.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/features/orders/customer_return_request.dart';
import 'package:app/features/account/company_admin_repository.dart';

SessionUser actor(
  Set<String> permissions, {
  String company = 'a',
  bool guest = false,
}) => SessionUser(
  id: 'principal',
  email: '',
  displayName: 'مستخدم',
  isLocalOnly: true,
  isGuest: guest,
  companyRoles: {
    company: CompanyRoleScope(
      roles: [guest ? 'guest' : 'staff'],
      permissions: permissions.toList(),
    ),
  },
);

class TestSession extends SessionController {
  static SessionUser value = actor({});
  @override
  Future<SessionUser> build() async => value;
}

void main() {
  test('registry exposes both controls and permits guest policy to explicitly select them', () {
    expect(
      registeredPermissions,
      containsAll(['screen:assistant', 'screen:chat']),
    );
    expect(
      guestPermissionCeiling,
      containsAll(['screen:assistant', 'screen:chat']),
    );
  });
  test(
    'chat and assistant are independent and company bound, including guest',
    () {
      final user = actor({'screen:chat'});
      expect(
        PermissionPolicy.screen(user, '/messages', companyId: 'a'),
        isTrue,
      );
      expect(
        PermissionPolicy.screen(user, '/assistant', companyId: 'a'),
        isFalse,
      );
      expect(
        PermissionPolicy.screen(user, '/messages', companyId: 'b'),
        isFalse,
      );
      expect(
        PermissionPolicy.screen(
          actor({}, guest: true),
          '/messages',
          companyId: 'a',
        ),
        isFalse,
      );
      expect(
        PermissionPolicy.screen(
          actor({'screen:chat'}, guest: true),
          '/messages',
          companyId: 'a',
        ),
        isTrue,
      );
    },
  );
  test('known admin contexts ignore spoofed route query', () {
    expect(
      assistantScreen('/admin/order-approvals?screen=collections'),
      AssistantScreen.approvals,
    );
    expect(assistantScreen('/admin/order-management'), AssistantScreen.routing);
    expect(assistantScreen('/admin/collections'), AssistantScreen.collections);
    expect(assistantScreen('/admin/customers'), AssistantScreen.customers);
  });
  test('admin prompts do not promote absent permissions', () {
    AssistantScope scope(Set<String> p) => AssistantScope(
      user: 'u',
      company: 'a',
      warehouse: null,
      permissions: p,
    );
    final denied = assistantPrompts(
      AssistantScreen.approvals,
      scope({'catalog:read'}),
    );
    expect(denied.any((p) => p.permission == 'screen:approvals'), isFalse);
    final allowed = assistantPrompts(
      AssistantScreen.approvals,
      scope({'screen:approvals'}),
    );
    expect(allowed.any((p) => p.intent == AssistantIntent.approval), isTrue);
  });
  test('screen-only roles are assignable without an admin role', () {
    expect(cloudAssignableRoles, containsAll(['assistant_user', 'chat_user']));
    expect(cloudAssignableRoles, isNot(contains('admin')));
  });
  testWidgets(
    'return intake is separate, receipt-bound and hidden from a different account',
    (tester) async {
      TestSession.value = actor({'orders:read'});
      Future<void> show(String owner, String status) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionProvider.overrideWith(TestSession.new),
              selectedCompanyProvider.overrideWith(SelectedCompanyFixture.new),
              customerReturnRequestsProvider.overrideWith(
                (ref, id) async => [],
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: CustomerReturnRequestPanel(
                  order: {
                    'id': 'order-reference',
                    'company_id': 'a',
                    'owner_account_id': owner,
                    'status': status,
                    'customer_received_at': 'recorded-receipt-reference',
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
      }

      await show('principal', 'delivered');
      expect(find.text('تقديم طلب إرجاع بضاعة'), findsOneWidget);
      expect(find.textContaining('24'), findsNothing);
      await show('another-principal', 'delivered');
      expect(find.text('تقديم طلب إرجاع بضاعة'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await show('principal', 'shipped');
      expect(find.text('تقديم طلب إرجاع بضاعة'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  test('order guidance distinguishes shipping from receipt and collection', () {
    expect(
      orderNextStep({'status': 'shipped'}),
      contains('انتظر تأكيد استلام العميل'),
    );
    expect(orderNextStep({'status': 'delivered'}), contains('ليس دفعة'));
    expect(orderNextStep({'status': 'unknown'}), contains('لا تفترض'));
    expect(orderPaymentHelp('credit'), contains('أهلية'));
    expect(orderPaymentHelp('bank_transfer'), contains('لا يعني اعتماده'));
  });
  test(
    'membership eligibility never accepts a different tenant or pending order',
    () {
      final row = {'company_id': 'a', 'customer_id': 'c', 'status': 'approved'};
      expect(CustomerMembershipRepository.eligibleOrder(row, 'a', 'c'), isTrue);
      expect(
        CustomerMembershipRepository.eligibleOrder(row, 'b', 'c'),
        isFalse,
      );
      expect(
        CustomerMembershipRepository.eligibleOrder(
          {...row, 'status': 'pending'},
          'a',
          'c',
        ),
        isFalse,
      );
    },
  );
  testWidgets('persona identity changes and honors reduced animation', (
    tester,
  ) async {
    Future<void> show(AssistantPersona p) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(body: AssistantAvatar(persona: p)),
          ),
        ),
      );
      await tester.pump();
    }

    await show(AssistantPersona.customerService);
    expect(find.byIcon(Icons.local_florist_rounded), findsOneWidget);
    await show(AssistantPersona.personal);
    expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    expect(find.byIcon(Icons.local_florist_rounded), findsNothing);
  });
  testWidgets('no collection permission displays exact required message', (
    tester,
  ) async {
    TestSession.value = actor({'screen:order-management', 'screen:assistant'});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(TestSession.new),
          selectedCompanyProvider.overrideWith(() => SelectedCompanyFixture()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: OrderAssistantGuidance(
              order: {'company_id': 'a', 'status': 'shipped'},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text(collectionPermissionNotice), findsOneWidget);
    await tester.tap(find.text('فتح شاشة التحصيل'));
    await tester.pump();
    expect(find.text(collectionPermissionNotice), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class SelectedCompanyFixture extends SelectedCompanyController {
  @override
  String? build() => 'a';
}
