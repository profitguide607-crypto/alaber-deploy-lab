import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/local_database.dart';
import '../networking/api_client.dart';
import '../routing/app_preferences.dart';
import '../session/session_providers.dart';

/// Pin before opening a draft or awaiting its prerequisites, not on submit.
bool Function() pinMetadataContext(WidgetRef ref, String company) {
  final actor = ref.read(sessionProvider).asData?.value;
  final database = ref.read(localDatabaseProvider).asData?.value;
  final network = ref.read(networkSettingsProvider);
  final dio = ref.read(dioProvider);
  final base = normalizeApiBaseUrl(dio.options.baseUrl);
  return () {
    try {
      return ref.context.mounted &&
          actor != null &&
          database != null &&
          base != null &&
          actor.isActive &&
          !actor.isGuest &&
          !actor.mustChangePassword &&
          identical(actor, ref.read(sessionProvider).asData?.value) &&
          identical(database, ref.read(localDatabaseProvider).asData?.value) &&
          !database.isClosed &&
          ref.read(selectedCompanyProvider) == company &&
          identical(network, ref.read(networkSettingsProvider)) &&
          identical(dio, ref.read(dioProvider)) &&
          base == normalizeApiBaseUrl(dio.options.baseUrl);
    } catch (_) {
      return false;
    }
  };
}
