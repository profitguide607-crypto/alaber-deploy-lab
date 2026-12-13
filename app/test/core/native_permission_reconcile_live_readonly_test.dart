import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:app/core/networking/native_identity_transport.dart';
import 'package:app/features/account/native_identity_import_service.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'native_definition_test_support.dart';
import 'native_changed_permission_test_support.dart';
import 'workspace_scope_test_support.dart';

class _RealReconcileHttp extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'actual Dart preview and consent restore a legitimately revoked original staff binding through real sealed AppModule HTTP; replay stays historical',
    () async {
      final x = NativeDefinitionFixture();
      Process? host;
      StreamSubscription<String>? output;
      StreamSubscription<List<int>>? errors;
      final events = StreamController<Map<String, dynamic>>();
      StreamIterator<Map<String, dynamic>>? iterator;
      try {
        await x.initialize();
        const staff = 'existing-local-staff';
        x.native.scope.store.put(
          type: 'session_user',
          id: staff,
          payload: {
            ...const SessionUser(
              id: staff,
              email: 'local-staff@example.invalid',
              displayName: 'Existing local staff',
              isLocalOnly: true,
              companyRoles: {
                localScopeCompany: CompanyRoleScope(
                  roles: ['staff'],
                  permissions: ['catalog:read'],
                ),
              },
            ).toJson(),
            'local_credential_id': 'existing-credential-scope',
          },
        );
        final identity = await x.native.service.preview(scopePassword),
            secret = List.generate(
              32,
              (_) => Random.secure()
                  .nextInt(256)
                  .toRadixString(16)
                  .padLeft(2, '0'),
            ).join();
        host = await Process.start(
          'node',
          ['test/fixtures/native-permission-reconcile-host.mjs'],
          workingDirectory: '${Directory.current.parent.path}/server',
          includeParentEnvironment: false,
          environment: {
            'PATH': Platform.environment['PATH'] ?? '/usr/bin:/bin',
          },
        );
        output = host.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen((line) {
              try {
                events.add(Map<String, dynamic>.from(jsonDecode(line) as Map));
              } catch (_) {}
            });
        errors = host.stderr.listen((_) {});
        iterator = StreamIterator(events.stream);
        host.stdin.writeln(
          jsonEncode({'secret': secret, 'workspaceId': identity.workspaceId}),
        );
        await host.stdin.flush();
        expect(
          await iterator.moveNext().timeout(const Duration(seconds: 25)),
          true,
        );
        final root = iterator.current['root'] as String;
        final endpoint = Uri.parse('$root/v1/');
        Future<T> real<T>(Future<T> Function() action) =>
            HttpOverrides.runZoned(
              action,
              createHttpClient: (context) =>
                  _RealReconcileHttp().createHttpClient(context),
            );
        Map<String, dynamic>? committed;
        Map<String, dynamic>? identityCommitted;
        x.native.process.respond = (c, current) {
          if (c['protocol'] == 'native-identity-reconcile-commit-v1') {
            identityCommitted = Map.from(c);
          }
          if (c['protocol'] == 'native-permission-reconcile-commit-v1') {
            committed = Map.from(c);
          }
          return real(
            () => transferNativeIdentity(
              endpoint: endpoint,
              launchNonce: secret,
              workspaceId: identity.workspaceId,
              payload: c,
              assertCurrent: current,
            ),
          );
        };
        await x.native.service.confirm(identity);
        await x.native.service.confirm(await x.preview());
        Future<NativeIdentityImportReview> review() => x.native.service.preview(
          scopePassword,
          definitionMapping: x.mapping,
          permissionsOnly: true,
        );
        await x.native.service.confirm(await review());
        Future<void> revoke() async {
          host!.stdin.writeln(
            jsonEncode({
              'action': 'revoke',
              'ownerId': localScopeOwner,
              'userId': staff,
              'companyId': localScopeCompany,
            }),
          );
          await host.stdin.flush();
          expect(
            await iterator!.moveNext().timeout(const Duration(seconds: 10)),
            true,
          );
          expect(iterator!.current['event'], 'revoked');
        }

        await revoke();
        final parent = await review(),
            index = parent.permissions!.scopes.indexWhere(
              (s) => s.userId == staff,
            );
        final preview = await x.native.service.previewPermissionReconciliation(
          parent,
          {index},
        );
        expect(preview.restoredScopes, 1);
        final result = await x.native.service.confirmPermissionReconciliation(
          preview,
        );
        expect(result['permissions_reconciled'], true);
        expect(result['authority_activated'], false);
        await revoke();
        final historical = await x.native.process.importIdentity(
          committed!,
          assertCurrent: () {},
        );
        expect(historical, result);
        final fresh = await review(),
            next = await x.native.service.previewPermissionReconciliation(
              fresh,
              {index},
            );
        expect(next.restoredScopes, 1);
        await x.native.service.confirmPermissionReconciliation(next);
        seedChangedPolicyStaff(x.native.scope.store);
        final policySource = await review();
        final policy = await x.native.service.previewPermissionReconciliation(
          policySource,
          {index},
          changedSource: true,
        );
        expect(policy.permissionDeltas.single['added'], ['catalog:write']);
        expect(policy.permissionDeltas.single['removed'], ['catalog:read']);
        final changed = await x.native.service.confirmPermissionReconciliation(
          policy,
        );
        expect(changed['changed_source_policy'], true);
        expect(changed['authority_activated'], false);
        await revoke();
        final replayPolicy = await x.native.process.importIdentity(
          committed!,
          assertCurrent: () {},
        );
        expect(replayPolicy, changed);
        final policyAgain = await review();
        final missingPolicy = await x.native.service
            .previewPermissionReconciliation(policyAgain, {
              index,
            }, changedSource: true);
        expect(missingPolicy.restoredScopes, 1);
        final legacy = await review();
        await expectLater(
          x.native.service.previewPermissionReconciliation(legacy, {index}),
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'rejected original restore after changed policy',
              'native_identity_result_unconfirmed',
            ),
          ),
        );

        final originalStaff = x.native.scope.store.get('session_user', staff)!;
        x.native.scope.store.put(
          type: 'session_user',
          id: staff,
          payload: {
            ...originalStaff,
            'login_identifier': 'reviewed-staff-login',
            'email': 'reviewed-staff-contact@example.invalid',
            'display_name': 'Reviewed staff identity',
          },
        );
        final sourceBefore = x.native.scope.f.db.entityRecords('session_user');
        final identityParent = await x.native.service.preview(scopePassword);
        final staffIdentityIndex = identityParent.identityUsers.indexWhere(
          (u) => u.id == staff,
        );
        expect(staffIdentityIndex, greaterThanOrEqualTo(0));
        final identityPreview = await x.native.service
            .previewIdentityReconciliation(identityParent, {
              staffIdentityIndex,
            });
        expect(identityPreview.changedUsers, 1);
        expect(
          (identityPreview.deltas.single['fields'] as List).map(
            (d) => d['field'],
          ),
          ['loginIdentifier', 'contactEmail', 'displayName'],
        );
        final identityResult = await x.native.service
            .confirmIdentityReconciliation(identityPreview);
        expect(identityResult['identities_reconciled'], true);
        expect(identityResult['grants_permissions'], false);
        expect(identityResult['authority_activated'], false);
        expect(
          await x.native.process.importIdentity(
            identityCommitted!,
            assertCurrent: () {},
          ),
          identityResult,
        );
        final sameSource = await x.native.service.preview(scopePassword);
        final samePreview = await x.native.service
            .previewIdentityReconciliation(sameSource, {staffIdentityIndex});
        expect(samePreview.changedUsers, 0);
        expect(x.native.scope.f.db.entityRecords('session_user'), sourceBefore);

        final originalCompany = x.native.scope.store.get(
          'company',
          localScopeCompany,
        )!;
        x.native.scope.store.put(
          type: 'company',
          id: localScopeCompany,
          payload: {
            ...originalCompany,
            'name_en': 'Reviewed canonical company',
          },
        );
        final definitionsParent = await x.native.service.preview(
          scopePassword,
          definitionMapping: x.mapping,
        );
        final definitionPreview = await x.native.service
            .previewDefinitionReconciliation(definitionsParent);
        expect(definitionPreview.changedRecords, 1);
        expect(definitionPreview.deltas.single['kind'], 'companies');
        final definitionResult = await x.native.service
            .confirmDefinitionReconciliation(definitionPreview);
        expect(definitionResult['definitions_reconciled'], true);
        expect(definitionResult['grants_permissions'], false);
        expect(definitionResult['authority_activated'], false);
        final definitionsAgain = await x.native.service.preview(
          scopePassword,
          definitionMapping: x.mapping,
        );
        final noDefinitions = await x.native.service
            .previewDefinitionReconciliation(definitionsAgain);
        expect(noDefinitions.changedRecords, 0);

        final http = _RealReconcileHttp().createHttpClient(null);
        try {
          final request = await http.postUrl(endpoint.resolve('auth/login'));
          request.headers.contentType = ContentType.json;
          request.write('{}');
          final response = await request.close();
          expect(response.statusCode, 423);
          await response.drain<void>();
        } finally {
          http.close(force: true);
        }
        expect(x.native.scope.f.db.pendingSyncCount(), 0);
        expect(x.native.scope.f.db.entityRecords('order'), isEmpty);
      } finally {
        if (host != null) {
          host.stdin.writeln('{"action":"stop"}');
          await host.stdin.close();
          try {
            await host.exitCode.timeout(const Duration(seconds: 8));
          } catch (_) {
            host.kill(ProcessSignal.sigkill);
            await host.exitCode;
          }
        }
        await iterator?.cancel();
        await output?.cancel();
        await errors?.cancel();
        await events.close();
        x.close();
      }
    },
    skip: Platform.environment['ALABER_RUN_NATIVE_IDENTITY_HTTP'] != '1'
        ? 'Explicit metadata HTTP opt-in required'
        : false,
  );
}
