import 'dart:async';

import 'package:app/core/database/local_entity_store.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/core/session/session_storage.dart';
import 'package:app/features/account/workspace_scope_review.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'guest_authority_test_support.dart';

// Public Argon2id interop vector only, not a product credential or business row.
const scopePassword = 'public-interop-vector-only-π';
const scopeCredential =
    '{"salt":"AAECAwQFBgcICQoLDA0ODw==","hash":"HCj0jJn1W6TgoPUafbSddyMmYHwPjDnxmw7FcCGJWEs="}';
const localScopeCompany = 'local-company-scope';
const localScopeWarehouse = 'local-warehouse-scope';
const localScopeOwner = 'existing-local-owner';
const localScopeEmail = 'local-owner@example.invalid';
const scopeAccount = SessionUser(
  id: 'existing-account-1',
  email: '',
  companyRoles: {
    guestCompany: CompanyRoleScope(
      permissions: ['companies:manage', 'users:manage'],
    ),
  },
);

class ScopeCredentialStorage extends GuestProbeStorage
    implements LocalCredentialStorage {
  String? credential = scopeCredential;
  Completer<void>? credentialGate, credentialEntered;
  int credentialReads = 0;
  @override
  Future<String?> readLocalCredential(String identifier) async {
    credentialReads++;
    if (credentialEntered != null && !credentialEntered!.isCompleted) {
      credentialEntered!.complete();
    }
    await credentialGate?.future;
    return identifier == 'existing-credential-scope' ? credential : null;
  }

  @override
  Future<void> writeLocalCredential(String identifier, String encoded) async =>
      throw StateError('readonly_scope_credential');
}

class WorkspaceScopeFixture {
  WorkspaceScopeFixture({this.extraOverrides = const []});
  final List<Override> extraOverrides;
  late final f = GuestProbeFixture(
    sessionStorage: storage,
    extraOverrides: extraOverrides,
  );
  final storage = ScopeCredentialStorage();
  Future<void> initialize() async {
    await f.initialize();
    f.store.put(
      type: 'company',
      id: localScopeCompany,
      payload: {
        'id': localScopeCompany,
        'name_ar': 'شركة محلية',
        'name_en': 'Local company',
        'local_only': true,
        'is_active': true,
      },
    );
    f.store.put(
      type: 'warehouse',
      id: localScopeWarehouse,
      payload: {
        'id': localScopeWarehouse,
        'company_id': localScopeCompany,
        'name_ar': 'مستودع محلي',
        'name_en': 'Local warehouse',
        'is_active': true,
      },
    );
    f.store.put(
      type: 'session_user',
      id: localScopeOwner,
      payload: {
        ...const SessionUser(
          id: localScopeOwner,
          email: localScopeEmail,
          displayName: 'Existing local owner',
          isLocalAdmin: true,
          isLocalOnly: true,
        ).toJson(),
        'local_credential_id': 'existing-credential-scope',
      },
    );
    (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
      scopeAccount,
    );
    f.container
        .read(selectedCompanyProvider.notifier)
        .select(localScopeCompany);
    f.container
        .read(selectedWarehouseProvider.notifier)
        .select(localScopeWarehouse);
    f.adapter.respond = (request) => f.adapter.jsonResponse(body(request));
  }

  WorkspaceScopeReviewer get service =>
      f.container.read(workspaceScopeReviewProvider);
  Future<WorkspaceScopeReview> preview({String password = scopePassword}) =>
      service.preview(
        localOwnerIdentifier: localScopeEmail,
        password: password,
        remoteCompanyId: guestCompany,
        remoteWarehouseId: guestWarehouse,
      );
  Map<String, dynamic> body(RequestOptions request) => {
    'protocol': 'workspace-scope-review-v1',
    'expected_owner_required': true,
    'owner_user_id': 'existing-account-1',
    'challenge': request.queryParameters['challenge'],
    'authority_id': 'a' * 64,
    'revision': 'b' * 64,
    'company': {
      'id': guestCompany,
      'name_ar': 'شركة الخادم',
      'name_en': 'Server company',
    },
    'warehouse': {
      'id': guestWarehouse,
      'company_id': guestCompany,
      'name_ar': 'مستودع الخادم',
      'name_en': 'Server warehouse',
    },
    'checked_at': DateTime.now().toUtc().toIso8601String(),
    'expires_at': DateTime.now()
        .toUtc()
        .add(const Duration(minutes: 1))
        .toIso8601String(),
    'grants_permissions': false,
    'data_imported': false,
    'authority_activated': false,
    'phone_ownership_verified': false,
  };
  List<Map<String, Object?>> get mappings => f.raw
      .select(
        "SELECT key,value FROM app_settings WHERE key LIKE 'workspace_scope_review_v1:%'",
      )
      .map((r) => Map<String, Object?>.from(r))
      .toList();
  LocalEntityStore get store => f.store;
  void close() => f.close();
}
