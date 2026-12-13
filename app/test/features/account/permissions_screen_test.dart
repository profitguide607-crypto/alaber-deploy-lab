import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/account/company_admin_repository.dart';
import 'package:app/features/account/permissions_screen.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';

class _TestSessionController extends SessionController {
  @override
  Future<SessionUser?> build() async => const SessionUser(
    id: 'cloud-manager',
    email: 'manager@example.test',
    companyRoles: {
      'company-1': CompanyRoleScope(
        permissions: ['companies:manage', 'screen:permissions'],
      ),
      'company-2': CompanyRoleScope(
        permissions: ['companies:manage', 'screen:permissions'],
      ),
    },
  );
}

class _TestNetworkSettingsController extends NetworkSettingsController {
  @override
  NetworkSettings build() => const NetworkSettings.defaults();

  @override
  Future<void> waitUntilLoaded() async {}
}

class _FakeCompanyAdminRepository extends CompanyAdminRepository {
  _FakeCompanyAdminRepository(super.ref);
  bool fail = false;
  final requests = <String>[];

  @override
  Future<List<Map<String, dynamic>>> cloudUsers(String companyId) async {
    requests.add(companyId);
    if (fail) {
      throw DioException(
        requestOptions: RequestOptions(path: '/companies/$companyId/users'),
        type: DioExceptionType.connectionError,
      );
    }
    return [
          {
            'id': 'member-$companyId',
            'email': '$companyId@example.test',
            'displayName': 'Member $companyId',
            'status': 'active',
            'membershipGrantedAt': '2026-10-24T10:00:00Z',
            'roles': ['accountant'],
            'permissions': ['accounting:read'],
          },
        ]
        .map(
          (member) => {
            'id': member['id'],
            'email': member['email'],
            'display_name': member['displayName'],
            'is_active': true,
            'membership_granted_at': member['membershipGrantedAt'],
            'companyRoles': [
              {
                'companyId': companyId,
                'roles': member['roles'],
                'permissions': member['permissions'],
              },
            ],
            'cloud_member': true,
          },
        )
        .toList();
  }
}

void main() {
  testWidgets(
    'requires explicit company selection and renders real fake API members read-only',
    (tester) async {
      late _FakeCompanyAdminRepository repository;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(_TestSessionController.new),
            networkSettingsProvider.overrideWith(
              _TestNetworkSettingsController.new,
            ),
            localCompaniesProvider.overrideWith(
              (ref) async => const [
                {
                  'id': 'company-1',
                  'name_ar': 'شركة واحد',
                  'name_en': 'Company One',
                },
                {
                  'id': 'company-2',
                  'name_ar': 'شركة اثنان',
                  'name_en': 'Company Two',
                },
              ],
            ),
            companyAdminRepositoryProvider.overrideWith(
              (ref) => repository = _FakeCompanyAdminRepository(ref),
            ),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            home: PermissionsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Select a company explicitly to view its members'),
        findsOneWidget,
      );

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Company One').last);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();

      expect(repository.requests, ['company-1']);
      expect(find.textContaining('company-1@example.test'), findsOneWidget);
      expect(find.text('Member company-1'), findsNWidgets(2));
      expect(find.text('Read accounting'), findsOneWidget);
      expect(find.text('accounting:read'), findsNothing);
      expect(find.text('Grant'), findsNothing);
      expect(find.text('Disable'), findsNothing);
      expect(find.text('Add user'), findsNothing);

      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(DropdownButtonFormField<String>, 'Company'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Company Two').last);
      await tester.pumpAndSettle();
      expect(repository.requests.last, 'company-2');
      expect(find.textContaining('company-2@example.test'), findsOneWidget);
      expect(find.textContaining('company-1@example.test'), findsNothing);
    },
  );

  testWidgets(
    'shows cloud read failure and retry control without a fake current user',
    (tester) async {
      late _FakeCompanyAdminRepository repository;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(_TestSessionController.new),
            networkSettingsProvider.overrideWith(
              _TestNetworkSettingsController.new,
            ),
            localCompaniesProvider.overrideWith(
              (ref) async => const [
                {
                  'id': 'company-1',
                  'name_ar': 'شركة واحد',
                  'name_en': 'Company One',
                },
              ],
            ),
            companyAdminRepositoryProvider.overrideWith((ref) {
              repository = _FakeCompanyAdminRepository(ref)..fail = true;
              return repository;
            }),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            home: PermissionsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Company One').last);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(find.text('manager@example.test'), findsNothing);
      expect(
        find.text('Server unavailable. Access changes cannot be made offline.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.refresh), findsOneWidget);
      repository.fail = false;
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle();
      expect(find.textContaining('company-1@example.test'), findsOneWidget);
    },
  );
}
