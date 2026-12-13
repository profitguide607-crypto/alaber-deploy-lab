import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/account/company_admin_repository.dart';
import 'package:app/features/account/permissions_screen.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _SessionController extends SessionController {
  _SessionController(this.write);
  final bool write;

  @override
  Future<SessionUser?> build() async => SessionUser(
    id: 'manager',
    email: 'manager@example.test',
    companyRoles: {
      'company-1': CompanyRoleScope(
        permissions: [
          'companies:manage',
          'screen:permissions',
          if (write) 'users:manage',
        ],
      ),
    },
  );
}

class _SplitCompanySessionController extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'manager',
    email: 'manager@example.test',
    companyRoles: {
      'company-1': CompanyRoleScope(
        permissions: ['companies:manage', 'screen:permissions'],
      ),
      'company-2': CompanyRoleScope(
        permissions: ['companies:manage', 'screen:permissions', 'users:manage'],
      ),
    },
  );
}

class _NetworkController extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults();
  @override
  Future<void> waitUntilLoaded() async {}
}

class _CloudRepository extends CompanyAdminRepository {
  _CloudRepository(super.ref);
  int fetchCount = 0;
  int? mutationStatus;
  bool networkFailure = false;
  List<String> roles = const ['admin', 'accountant'];
  int grants = 0;

  @override
  Future<List<Map<String, dynamic>>> cloudUsers(String companyId) async {
    fetchCount++;
    return [
      {
        'id': 'member-1',
        'email': 'member@example.test',
        'display_name': 'Member One',
        'is_active': true,
        'roles': roles,
        'permissions': ['accounting:read'],
        'companyRoles': [
          {'companyId': companyId, 'roles': roles, 'permissions': ['accounting:read']},
        ],
      },
    ];
  }

  DioException _error(String path) => networkFailure
      ? DioException(requestOptions: RequestOptions(path: path), type: DioExceptionType.connectionError)
      : DioException(
          requestOptions: RequestOptions(path: path),
          response: Response(requestOptions: RequestOptions(path: path), statusCode: mutationStatus),
          type: DioExceptionType.badResponse,
        );

  void _maybeFail(String path) {
    if (networkFailure || mutationStatus != null) throw _error(path);
  }

  @override
  Future<void> grantMembership(String companyId, String email) async {
    _maybeFail('/companies/company-1/memberships');
    grants++;
  }

  @override
  Future<void> revokeMembership(String companyId, String userId) async =>
      _maybeFail('/companies/$companyId/access/$userId/revoke');

  @override
  Future<void> assignRole(String companyId, String userId, String roleCode) async =>
      _maybeFail('/companies/$companyId/users/$userId/roles');

  @override
  Future<void> removeRole(String companyId, String userId, String roleCode) async =>
      _maybeFail('/companies/$companyId/users/$userId/roles/$roleCode');
}

Widget _screen(bool write, _CloudRepository Function(Ref) repository) => ProviderScope(
  overrides: [
    sessionProvider.overrideWith(() => _SessionController(write)),
    networkSettingsProvider.overrideWith(_NetworkController.new),
    localCompaniesProvider.overrideWith((ref) async => const [
      {'id': 'company-1', 'name_ar': 'شركة واحد', 'name_en': 'Company One'},
    ]),
    companyAdminRepositoryProvider.overrideWith(repository),
  ],
  child: const MaterialApp(locale: Locale('en'), home: PermissionsScreen()),
);

Future<void> _showMemberPanel(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.drag(find.byType(ListView).first, const Offset(0, -600));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('viewer with company and screen manage but no users manage has no cloud write controls', (tester) async {
    late _CloudRepository repository;
    await tester.pumpWidget(_screen(false, (ref) => repository = _CloudRepository(ref)));
    await _showMemberPanel(tester);
    expect(find.byTooltip('Grant membership'), findsNothing);
    expect(find.byTooltip('Revoke membership'), findsNothing);
    expect(find.text('Add role'), findsNothing);
    expect(find.byType(InputChip), findsNothing);
    expect(find.text('Admin'), findsOneWidget);
    expect(repository.fetchCount, 1);
  });

  testWidgets('entitled manager sees role/member controls but admin stays read-only', (tester) async {
    await tester.pumpWidget(_screen(true, (ref) => _CloudRepository(ref)));
    await _showMemberPanel(tester);
    expect(find.byTooltip('Grant membership'), findsOneWidget);
    expect(find.byTooltip('Revoke membership'), findsOneWidget);
    expect(find.text('Add role'), findsOneWidget);
    expect(find.byType(InputChip), findsOneWidget);
    expect(find.text('Admin'), findsOneWidget);
  });

  testWidgets('write permission is never combined across company scopes', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_SplitCompanySessionController.new),
        networkSettingsProvider.overrideWith(_NetworkController.new),
        localCompaniesProvider.overrideWith((ref) async => const [
          {'id': 'company-1', 'name_en': 'Company One'},
          {'id': 'company-2', 'name_en': 'Company Two'},
        ]),
        companyAdminRepositoryProvider.overrideWith((ref) => _CloudRepository(ref)),
      ],
      child: const MaterialApp(locale: Locale('en'), home: PermissionsScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Select a company explicitly to view its members'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Company One').last);
    await _showMemberPanel(tester);
    expect(find.byTooltip('Grant membership'), findsNothing);
    expect(find.byTooltip('Revoke membership'), findsNothing);
    expect(find.text('Add role'), findsNothing);
  });

  testWidgets('membership grant waits for success then fetches users again', (tester) async {
    late _CloudRepository repository;
    await tester.pumpWidget(_screen(true, (ref) => repository = _CloudRepository(ref)));
    await _showMemberPanel(tester);
    final grantButton = find.byTooltip('Grant membership');
    await tester.ensureVisible(grantButton);
    await tester.pumpAndSettle();
    await tester.tap(grantButton);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '  NEW@EXAMPLE.TEST ');
    await tester.tap(find.widgetWithText(FilledButton, 'Grant membership'));
    await tester.pumpAndSettle();
    expect(repository.grants, 1);
    expect(repository.fetchCount, 2);
    expect(find.text('Membership granted by server'), findsOneWidget);
  });

  for (final caseData in <({int? status, bool network, String expected})>[
    (status: null, network: true, expected: 'Server unavailable. Access changes cannot be made offline.'),
    (status: 403, network: false, expected: 'You cannot manage members or roles in this company.'),
    (status: 409, network: false, expected: 'The change was blocked to protect access integrity; this may be the last active manager.'),
  ]) {
    testWidgets('mutation failure is localized and does not reveal exception: ${caseData.status ?? 'network'}', (tester) async {
      await tester.pumpWidget(_screen(true, (ref) => _CloudRepository(ref)
        ..mutationStatus = caseData.status
        ..networkFailure = caseData.network));
      await _showMemberPanel(tester);
      await tester.tap(find.byTooltip('Revoke membership'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Revoke membership'));
      await tester.pumpAndSettle();
      expect(find.text(caseData.expected), findsOneWidget);
      expect(find.textContaining('DioException'), findsNothing);
    });
  }
}
