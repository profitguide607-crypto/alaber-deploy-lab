import '../auth/auth_repository.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/authorization/permission_policy.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'local_search_service.dart';
import 'search_registry.dart';

/// Recreated on logout/company/permission changes: no cross-session suggestions.
final localSearchProvider = FutureProvider.autoDispose<LocalSearchService>((
  ref,
) async {
  final company = ref.watch(selectedCompanyProvider);
  final user = ref.watch(sessionProvider).asData?.value;
  if (company == null ||
      user == null ||
      !user.isActive ||
      user.mustChangePassword ||
      user.isGuest) {
    throw StateError('search_session_required');
  }
  final warehouse = ref.watch(selectedWarehouseProvider) ?? '';
  final db = await ref.watch(localDatabaseProvider.future);
  final available = LocalEntityStore(db)
      .list('company')
      .map((c) => '${c['id']}')
      .toSet();
  if (!available.contains(company)) {
    throw StateError('search_company_unavailable');
  }
  final allowed = searchSpecs
      .where(
        (s) => PermissionPolicy.route(
          user,
          s.route,
          companyId: company,
          availableCompanyIds: available,
        ),
      )
      .map((s) => s.topic)
      .toSet();
  final scope = 'account=${user.id};company=$company;warehouse=$warehouse';
  return LocalSearchService(
    db,
    company: company,
    allowedTopics: allowed,
    scope: scope,
    canRead: (topic) {
      if (!ref.mounted ||
          db.isClosed ||
          !identical(ref.read(localDatabaseProvider).asData?.value, db) ||
          !identical(ref.read(sessionProvider).asData?.value, user) ||
          ref.read(selectedCompanyProvider) != company ||
          (ref.read(selectedWarehouseProvider) ?? '') != warehouse) {
        return false;
      }
      final fresh = LocalEntityStore(db).get('session_user', user.id);
      if (user.isLocalOnly && fresh == null) return false;
      final current = fresh == null ? user : SessionUser.fromJson(fresh);
      if (!current.isActive || current.mustChangePassword || current.isGuest) {
        return false;
      }
      return PermissionPolicy.route(
        current,
        searchSpec(topic).route,
        companyId: company,
        availableCompanyIds: available,
      );
    },
  );
});
