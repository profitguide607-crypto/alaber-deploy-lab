import 'package:app/core/database/local_database.dart';
import 'package:app/core/database/workspace_access_error.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ProviderContainer failedWorkspace() => ProviderContainer(
    overrides: [
      localDatabaseProvider.overrideWith(
        (ref) async =>
            throw WorkspaceAccessError(WorkspaceAccessError.openTimedOut),
      ),
    ],
  );
  test(
    'failed company restoration remains null without uncaught future error',
    () async {
      final container = failedWorkspace();
      addTearDown(container.dispose);
      expect(container.read(selectedCompanyProvider), null);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(selectedCompanyProvider), null);
    },
  );
  test(
    'failed warehouse restoration cannot invent a fallback warehouse',
    () async {
      final container = failedWorkspace();
      addTearDown(container.dispose);
      expect(container.read(selectedWarehouseProvider), null);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(selectedWarehouseProvider), null);
    },
  );
  test(
    'network readiness preserves original error despite background observation',
    () async {
      final container = failedWorkspace();
      addTearDown(container.dispose);
      expect(container.read(networkSettingsProvider).allowsNetwork, false);
      final readiness = container
          .read(networkSettingsProvider.notifier)
          .waitUntilLoaded();
      await expectLater(
        readiness,
        throwsA(
          isA<WorkspaceAccessError>().having(
            (e) => e.message,
            'safe error',
            WorkspaceAccessError.openTimedOut,
          ),
        ),
      );
      expect(container.read(networkSettingsProvider).allowsNetwork, false);
    },
  );
}
