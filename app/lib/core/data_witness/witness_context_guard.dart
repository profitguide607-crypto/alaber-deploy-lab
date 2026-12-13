import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/local_database.dart';
import '../routing/app_preferences.dart';
import '../session/session_providers.dart';

/// INACTIVE factory. Reads existing authority/maintenance flags ONLY; never
/// opens a business DB or adds a provider. Must capture before file/network IO.
/// Returns a synchronous fence used at EVERY asynchronous protocol boundary.
void Function() captureWitnessContextGuard(Ref ref, String company) {
  final database = ref.read(localDatabaseProvider).asData?.value;
  final actor = ref.read(sessionProvider).asData?.value;
  final endpoint = ref.read(networkSettingsProvider).effectiveApiBaseUrl;
  void check() {
    final now = ref.read(sessionProvider).asData?.value;
    if (database == null ||
        database.isClosed ||
        database.isMaintenanceActive ||
        database.requiresRestoreReview ||
        actor == null ||
        !identical(actor, now) ||
        !actor.isActive ||
        actor.isGuest ||
        actor.mustChangePassword ||
        !actor.companyRoles.containsKey(company) ||
        ref.read(selectedCompanyProvider) != company ||
        !identical(database, ref.read(localDatabaseProvider).asData?.value) ||
        ref.read(networkSettingsProvider).effectiveApiBaseUrl != endpoint) {
      throw LocalWriteBlocked('repository_context_changed');
    }
  }

  check();
  return check;
}
