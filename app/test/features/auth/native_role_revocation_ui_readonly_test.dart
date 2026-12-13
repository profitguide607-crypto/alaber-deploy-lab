import 'dart:async';

import 'package:flutter_localizations/flutter_localizations.dart';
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
  void replace(SessionUser actor) => state = AsyncData(actor);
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
  List<String> roles = ['admin', nativeRole];
  int removals = 0;
  Completer<void>? delay;
  String? removedRole;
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
          {
            'companyId': companyId,
            'roles': roles,
            'permissions': ['accounting:read'],
          },
        ],
      },
    ];
  }

  DioException _error(String path) => networkFailure
      ? DioException(
          requestOptions: RequestOptions(path: path),
          type: DioExceptionType.connectionError,
        )
      : DioException(
          requestOptions: RequestOptions(path: path),
          response: Response(
            requestOptions: RequestOptions(path: path),
            statusCode: mutationStatus,
          ),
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
  Future<void> assignRole(
    String companyId,
    String userId,
    String roleCode,
  ) async => _maybeFail('/companies/$companyId/users/$userId/roles');

  @override
  Future<void> removeRole(
    String companyId,
    String userId,
    String roleCode,
  ) async {
    _maybeFail('/companies/$companyId/users/$userId/roles/$roleCode');
    removals++;
    removedRole = roleCode;
    await delay?.future;
    roles = roles.where((r) => r != roleCode).toList();
  }
}

final nativeRole = 'native:v1:${'a' * 64}';
Widget _screen(
  bool write,
  _CloudRepository Function(Ref) repository, {
  String language = 'en',
}) => ProviderScope(
  overrides: [
    sessionProvider.overrideWith(() => _SessionController(write)),
    networkSettingsProvider.overrideWith(_NetworkController.new),
    localCompaniesProvider.overrideWith(
      (ref) async => const [
        {'id': 'company-1', 'name_ar': 'شركة واحد', 'name_en': 'Company One'},
      ],
    ),
    companyAdminRepositoryProvider.overrideWith(repository),
  ],
  child: MaterialApp(
    locale: Locale(language),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const PermissionsScreen(),
  ),
);

Future<void> _showMemberPanel(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.drag(find.byType(ListView).first, const Offset(0, -600));
  await tester.pumpAndSettle();
}

void main() {
  Future<void> open(WidgetTester tester) async {
    final chip = find.byType(InputChip);
    await tester.ensureVisible(chip);
    tester.widget<InputChip>(chip).onDeleted!();
    await tester.pumpAndSettle();
  }

  testWidgets(
    'view-only manager sees localized native permission name and no revoke button or hash',
    (tester) async {
      await tester.pumpWidget(_screen(false, (ref) => _CloudRepository(ref)));
      await _showMemberPanel(tester);
      expect(find.text('Imported company permissions'), findsOneWidget);
      expect(find.byType(InputChip), findsNothing);
      expect(find.textContaining('native:v1:'), findsNothing);
    },
  );
  testWidgets(
    'revocation requires separate confirmation and refreshes only after success',
    (tester) async {
      late _CloudRepository r;
      await tester.pumpWidget(
        _screen(true, (ref) => r = _CloudRepository(ref)),
      );
      await _showMemberPanel(tester);
      await open(tester);
      expect(r.removals, 0);
      expect(find.textContaining('native:v1:'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Remove role'));
      await tester.pumpAndSettle();
      expect(r.removals, 1);
      expect(r.removedRole, nativeRole);
      expect(r.fetchCount, 2);
      expect(find.text('Imported company permissions'), findsNothing);
    },
  );
  testWidgets('cancel never submits native role removal', (tester) async {
    late _CloudRepository r;
    await tester.pumpWidget(_screen(true, (ref) => r = _CloudRepository(ref)));
    await _showMemberPanel(tester);
    await open(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(r.removals, 0);
    expect(r.fetchCount, 1);
  });
  testWidgets(
    'changed account before confirmation invalidates old consent even when the new account also has both permissions',
    (tester) async {
      late _CloudRepository r;
      await tester.pumpWidget(
        _screen(true, (ref) => r = _CloudRepository(ref)),
      );
      await _showMemberPanel(tester);
      await open(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PermissionsScreen)),
      );
      (container.read(sessionProvider.notifier) as _SessionController).replace(
        const SessionUser(
          id: 'another-manager',
          email: '',
          companyRoles: {
            'company-1': CompanyRoleScope(
              permissions: [
                'companies:manage',
                'users:manage',
                'screen:permissions',
              ],
            ),
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Remove role'));
      await tester.pumpAndSettle();
      expect(r.removals, 0);
    },
  );
  testWidgets(
    'changed scope during the request cannot publish old-context success',
    (tester) async {
      late _CloudRepository r;
      await tester.pumpWidget(
        _screen(
          true,
          (ref) => r = _CloudRepository(ref)..delay = Completer<void>(),
        ),
      );
      await _showMemberPanel(tester);
      await open(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Remove role'));
      await tester.pumpAndSettle();
      expect(r.removals, 1);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(PermissionsScreen)),
      );
      container
          .read(selectedWarehouseProvider.notifier)
          .select('changed-warehouse');
      r.delay!.complete();
      await tester.pumpAndSettle();
      expect(r.fetchCount, 1);
      expect(find.text('Role removed by server'), findsNothing);
    },
  );
  testWidgets(
    'server conflict leaves native role visible and never reports success',
    (tester) async {
      late _CloudRepository r;
      await tester.pumpWidget(
        _screen(true, (ref) => r = _CloudRepository(ref)..mutationStatus = 409),
      );
      await _showMemberPanel(tester);
      await open(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Remove role'));
      await tester.pumpAndSettle();
      expect(r.removals, 0);
      expect(r.fetchCount, 1);
      expect(find.text('Imported company permissions'), findsOneWidget);
      expect(find.textContaining('DioException'), findsNothing);
    },
  );
  for (final language in ['ar', 'en']) {
    testWidgets(
      '390px $language role label and confirmation contain no internal hash and do not overflow',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          _screen(true, (ref) => _CloudRepository(ref), language: language),
        );
        await _showMemberPanel(tester);
        await open(tester);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('native:v1:'), findsNothing);
      },
    );
  }
}
