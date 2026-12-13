import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import 'engine/catalog_engine_repository.dart';
import 'engine/catalog_engine_models.dart';

class CatalogWriteRepository {
  CatalogWriteRepository(this.ref);
  final Ref ref;
  bool _allowed(
    CatalogEngineRepository repo,
    CatalogEngineDraft draft,
    String actor,
    bool stockChange,
  ) {
    final user = ref.read(sessionProvider).asData?.value;
    if (user == null ||
        user.id != actor ||
        user.isGuest ||
        !user.isActive ||
        user.mustChangePassword ||
        draft.companyId == null ||
        ref.read(selectedCompanyProvider) != draft.companyId ||
        !identical(
          ref.read(localDatabaseProvider).asData?.value,
          repo.store.database,
        )) {
      return false;
    }
    final saved = user.isLocalOnly
        ? repo.store.get('session_user', actor)
        : null;
    if (user.isLocalOnly && saved == null) return false;
    final live = saved == null ? user : SessionUser.fromJson(saved);
    return live.id == actor &&
        live.isLocalOnly &&
        user.isLocalOnly &&
        repo.store.database.syncMetadata('local_session_user_id') == actor &&
        [true, 1].contains(
          repo.store.get('company', draft.companyId!)?['local_only'],
        ) &&
        live.isActive &&
        !live.isGuest &&
        !live.mustChangePassword &&
        live.hasPermissionFor(draft.companyId!, 'catalog:write') &&
        (!stockChange ||
            (live.hasPermissionFor(draft.companyId!, 'inventory:write') &&
                live.hasPermissionFor(draft.companyId!, 'accounting:write')));
  }

  Future<bool> setPublished(
    CatalogEngineRepository repo,
    String id,
    bool published,
  ) {
    final draft = repo.byId(id);
    final actor = ref.read(sessionProvider).asData?.value?.id ?? '';
    bool allowed() => draft != null && _allowed(repo, draft, actor, false);
    return runRepositoryWork(
      ref,
      () async => repo.setPublished(id, published: published),
      isAllowed: allowed,
    );
  }

  Future<int> importDrafts(
    CatalogEngineRepository repo,
    List<CatalogEngineDraft> drafts, {
    bool skipExisting = false,
  }) {
    final actor = ref.read(sessionProvider).asData?.value?.id ?? '';
    final snapshot = List<CatalogEngineDraft>.unmodifiable(drafts);
    bool allowed() =>
        snapshot.isNotEmpty &&
        snapshot.length <= 500 &&
        snapshot.every(
          (d) =>
              !d.published &&
              d.stockQty == 0 &&
              (d.warehouseId == null || d.warehouseId!.isEmpty) &&
              _allowed(repo, d, actor, false),
        );
    return runRepositoryWork(
      ref,
      () async => repo.store.database.transaction(() {
        if (!allowed()) throw StateError('catalogue_import_scope_changed');
        final company = snapshot.first.companyId;
        final existing = repo
            .products(companyId: company)
            .map((p) => p.sku.trim().toLowerCase())
            .toSet();
        final seen = <String>{};
        var count = 0;
        for (final draft in snapshot) {
          final key = draft.sku.trim().toLowerCase();
          if (!seen.add(key) ||
              draft.id != null ||
              draft.companyId != company) {
            throw StateError('catalogue_import_duplicate_or_mixed_scope');
          }
          if (existing.contains(key)) {
            if (skipExisting) continue;
            throw StateError('catalogue_duplicate_sku');
          }
          final result = repo.save(draft, actor: actor, expectedQuantity: 0);
          if (!result.persisted) {
            throw StateError('catalogue_import_not_persisted');
          }
          count++;
        }
        if (!allowed()) throw StateError('catalogue_import_scope_changed');
        return count;
      }),
      isAllowed: allowed,
    );
  }

  Future<CatalogSaveResult> save(
    CatalogEngineRepository repo,
    CatalogEngineDraft draft, {
    required int expectedQuantity,
    required String operationId,
    required String reason,
  }) {
    final actor = ref.read(sessionProvider).asData?.value?.id ?? '';
    final stockChange = expectedQuantity != draft.stockQty;
    return runRepositoryWork(
      ref,
      () async => repo.save(
        draft,
        actor: actor,
        expectedQuantity: expectedQuantity,
        operationId: operationId,
        adjustmentReason: reason,
      ),
      isAllowed: () => _allowed(repo, draft, actor, stockChange),
    );
  }
}

final catalogWriteRepositoryProvider = Provider(
  (ref) => CatalogWriteRepository(ref),
);
