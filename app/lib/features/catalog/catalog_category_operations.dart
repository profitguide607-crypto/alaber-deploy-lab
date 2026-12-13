part of 'catalog_admin_repository.dart';

/// This bounded path creates category metadata only. Product variants, prices,
/// publish, stock commands and payments retain separate review requirements.
mixin _CatalogCategoryOperations on _CatalogAdminCore {
  Future<Map<String, dynamic>> _createCategory(
    String company,
    Map<String, dynamic> body,
  ) {
    final draft = CatalogCategoryAcknowledgement.draft(company, body);
    final actor = _ref.read(sessionProvider).asData?.value;
    final database = _ref.read(localDatabaseProvider).asData?.value;
    final network = _ref.read(networkSettingsProvider);
    final dio = _ref.read(dioProvider);
    final base = normalizeApiBaseUrl(dio.options.baseUrl);
    bool current() {
      try {
        return actor != null &&
            database != null &&
            actor.isActive &&
            !actor.isGuest &&
            !actor.mustChangePassword &&
            actor.hasPermissionFor(company, 'catalog:write') &&
            _ref.read(selectedCompanyProvider) == company &&
            identical(actor, _ref.read(sessionProvider).asData?.value) &&
            identical(
              database,
              _ref.read(localDatabaseProvider).asData?.value,
            ) &&
            identical(network, _ref.read(networkSettingsProvider)) &&
            identical(dio, _ref.read(dioProvider)) &&
            base != null &&
            base == normalizeApiBaseUrl(dio.options.baseUrl);
      } catch (_) {
        return false;
      }
    }

    if (!current()) {
      return Future.error(StateError('catalogue_category_context_required'));
    }
    return runRepositoryWork(_ref, () async {
      final db = database!;
      // runRepositoryWork owns the lifetime/write fence; check context before
      // any store access after its initial await. No replacement DB is opened.
      if (!current() || db.isClosed) {
        throw StateError('catalogue_category_context_changed');
      }
      final store = LocalEntityStore(db);
      final owner = store.get('company', company);
      if (!current() ||
          owner == null ||
          owner['id'] != company ||
          [false, 0].contains(owner['is_active'])) {
        throw StateError('catalogue_category_company_invalid');
      }
      final localCompany = [true, 1].contains(owner['local_only']);
      _checkCategoryRows(store, company, draft);
      if (localCompany) {
        final saved = store.get('session_user', actor!.id);
        final persisted = saved == null ? null : SessionUser.fromJson(saved);
        if (!CompanyCategoriesRepository.allowed(
              actor,
              persisted,
              owner,
              company,
              _ref.read(selectedCompanyProvider),
              write: true,
            ) ||
            db.syncMetadata('local_session_user_id') != actor.id) {
          throw StateError('catalogue_category_local_authority_required');
        }
        return db.transaction(() {
          if (!current()) {
            throw StateError('catalogue_category_context_changed');
          }
          _checkCategoryRows(store, company, draft);
          final id = _id('local-category');
          final key = '$company:$id';
          if (store.get('category', id) != null ||
              store.get('admin_category', key) != null ||
              db.hasOutstandingSyncOperation('category', id) ||
              db.hasOutstandingSyncOperation('admin_category', key)) {
            throw StateError('catalogue_category_identity_collision');
          }
          final row = _categoryPayload(company, id, draft);
          store.put(type: 'category', id: id, payload: row);
          store.put(type: 'admin_category', id: key, payload: row);
          for (final stored in [
            store.get('category', id),
            store.get('admin_category', key),
          ]) {
            final checked = CatalogCategoryAcknowledgement.verify(
              company,
              draft,
              stored,
              local: true,
            );
            if (checked['id'] != id) {
              throw StateError('catalogue_category_readback_mismatch');
            }
          }
          return row;
        });
      }
      if (actor!.isLocalOnly ||
          !network.allowsNetwork ||
          db.requiresRestoreReview) {
        throw StateError('catalogue_category_online_authority_required');
      }
      // No automatic local fallback, redirect, generated retry key or replay.
      return awaitCatalogCategoryCreate(
        company: company,
        body: draft,
        isCurrent: current,
        send: (wire) async =>
            (await dio.post<Map<String, dynamic>>(
              '/catalog/companies/${Uri.encodeComponent(company)}/categories',
              data: wire,
              options: Options(followRedirects: false),
            )).data ??
            {},
        cache: (row) {
          final id = row['id'] as String;
          store.put(
            type: 'admin_category',
            id: '$company:$id',
            payload: {...row, 'company_id': company},
          );
        },
      );
    }, isAllowed: current);
  }

  void _checkCategoryRows(
    LocalEntityStore store,
    String company,
    Map<String, dynamic> draft,
  ) {
    for (final type in ['category', 'admin_category']) {
      for (final row in store.list(type)) {
        final scopes = [
          row['company_id'],
          row['companyId'],
          row['_company'],
        ].where((value) => value != null).toList();
        if (scopes.isNotEmpty && scopes.every((value) => value != company)) {
          continue;
        }
        final id = row['id'];
        final record = type == 'admin_category' ? '$company:$id' : '$id';
        if ([true, 1].contains(row['local_pending']) ||
            (id is String &&
                store.database.hasOutstandingSyncOperation(type, record))) {
          throw StateError('catalogue_category_pending_requires_review');
        }
        if (row['slug'] == draft['slug']) {
          throw StateError('catalogue_category_slug_requires_review');
        }
      }
    }
  }
}
