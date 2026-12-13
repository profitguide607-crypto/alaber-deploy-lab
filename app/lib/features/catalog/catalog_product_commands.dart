part of 'catalog_admin_repository.dart';

/// Separate command contracts: create can include initial prices; update cannot
/// include variants/prices; price and publish are explicit independent actions.
mixin _CatalogProductCommands
    on _CatalogAdminCore, _CatalogAdminOperations, _CatalogAdminPricing {
  Future<Map<String, dynamic>> _productCommand(
    CatalogProductCommand command,
    String company,
    String? target,
    Map<String, dynamic> body,
  ) {
    final sent = CatalogProductRequest.snapshot(command, body);
    final actor = _ref.read(sessionProvider).asData?.value;
    final db = _ref.read(localDatabaseProvider).asData?.value;
    final network = _ref.read(networkSettingsProvider);
    final dio = _ref.read(dioProvider);
    final base = normalizeApiBaseUrl(dio.options.baseUrl);
    bool current() {
      try {
        return !_ref.read(localDatabaseProvider).isLoading &&
            !_ref.read(localDatabaseProvider).hasError &&
            !_ref.read(sessionProvider).isLoading &&
            !_ref.read(sessionProvider).hasError &&
            CatalogProductRequest.identity(company) &&
            actor != null &&
            db != null &&
            actor.isActive &&
            !actor.isGuest &&
            !actor.mustChangePassword &&
            actor.hasPermissionFor(company, 'catalog:write') &&
            _ref.read(selectedCompanyProvider) == company &&
            identical(actor, _ref.read(sessionProvider).asData?.value) &&
            identical(db, _ref.read(localDatabaseProvider).asData?.value) &&
            identical(network, _ref.read(networkSettingsProvider)) &&
            identical(dio, _ref.read(dioProvider)) &&
            base != null &&
            base == normalizeApiBaseUrl(dio.options.baseUrl);
      } catch (_) {
        return false;
      }
    }

    if (!current() ||
        (command != CatalogProductCommand.create &&
            !CatalogProductRequest.identity(target))) {
      return Future.error(StateError('catalogue_product_context_required'));
    }
    return runRepositoryWork(_ref, () async {
      if (!current() || db!.isClosed) {
        throw StateError('catalogue_product_context_changed');
      }
      final store = LocalEntityStore(db);
      final owner = store.get('company', company);
      if (owner == null ||
          owner['id'] != company ||
          ![true, 1].contains(owner['is_active'])) {
        throw StateError('catalogue_product_company_invalid');
      }
      final currency = owner['functional_currency'] ?? owner['currency'];
      if (currency is! String || currency.trim().isEmpty) {
        throw StateError('catalogue_product_currency_required');
      }
      _checkProductPending(store, company);
      if (target != null &&
          db.hasOutstandingSyncOperation(
            command == CatalogProductCommand.price
                ? 'admin_price'
                : 'admin_product',
            '$company:$target',
          )) {
        throw StateError('catalogue_product_pending_requires_review');
      }
      final category = sent['categoryId'];
      if (category != null) {
        final row =
            store.get('admin_category', '$company:$category') ??
            store.get('category', category as String);
        if (row == null ||
            row['id'] != category ||
            [false, 0].contains(row['is_active']) ||
            row['local_pending'] == true ||
            [
              row['company_id'],
              row['companyId'],
              row['_company'],
            ].any((v) => v != null && v != company) ||
            db.hasOutstandingSyncOperation('category', category as String) ||
            db.hasOutstandingSyncOperation(
              'admin_category',
              '$company:$category',
            )) {
          throw StateError('catalogue_product_category_requires_review');
        }
      }
      if ([true, 1].contains(owner['local_only'])) {
        if (command == CatalogProductCommand.publish) {
          throw StateError('catalogue_local_publication_acceptance_required');
        }
        final saved = store.get('session_user', actor!.id);
        if (!CompanyCategoriesRepository.allowed(
              actor,
              saved == null ? null : SessionUser.fromJson(saved),
              owner,
              company,
              _ref.read(selectedCompanyProvider),
              write: true,
            ) ||
            db.syncMetadata('local_session_user_id') != actor.id) {
          throw StateError('catalogue_product_local_authority_required');
        }
        return db.transaction(() {
          if (!current()) throw StateError('catalogue_product_context_changed');
          final row = switch (command) {
            CatalogProductCommand.create => _createProductLocal(
              store,
              company,
              sent,
            ),
            CatalogProductCommand.update => _updateProductLocal(
              store,
              company,
              target!,
              sent,
            ),
            CatalogProductCommand.price => _setPriceLocal(
              store,
              company,
              target!,
              sent['amountMinor'] as int,
            ),
            CatalogProductCommand.publish => _publishLocal(
              store,
              company,
              target!,
            ),
          };
          _assertRowScope(company, row);
          if (!current() ||
              row['local_only'] != true ||
              row['local_pending'] == true) {
            throw StateError('catalogue_product_local_readback_failed');
          }
          final type = command == CatalogProductCommand.price
              ? 'admin_price'
              : 'admin_product';
          final id = command == CatalogProductCommand.create
              ? row['id']
              : target;
          final readback = store.get(type, '$company:$id');
          final matches = command == CatalogProductCommand.price
              ? (readback != null &&
                    readback['amount_minor'] == sent['amountMinor'] &&
                    readback['variant_id'] == target &&
                    readback['company_id'] == company)
              : readback != null && _sameProductValue(readback, row);
          if (!matches) {
            throw StateError('catalogue_product_local_readback_failed');
          }
          return row;
        });
      }
      if (actor!.isLocalOnly ||
          !network.allowsNetwork ||
          db.requiresRestoreReview) {
        throw StateError('catalogue_product_online_authority_required');
      }
      final root = '/catalog/companies/${Uri.encodeComponent(company)}';
      final path = switch (command) {
        CatalogProductCommand.create => '$root/products',
        CatalogProductCommand.update =>
          '$root/products/${Uri.encodeComponent(target!)}',
        CatalogProductCommand.price =>
          '$root/variants/${Uri.encodeComponent(target!)}/prices',
        CatalogProductCommand.publish =>
          '$root/products/${Uri.encodeComponent(target!)}/publish',
      };
      return awaitCatalogProductCommand(
        command: command,
        company: company,
        target: target,
        currency: currency,
        body: sent,
        isCurrent: current,
        send: (wire) async {
          final options = Options(followRedirects: false);
          final response =
              command == CatalogProductCommand.update ||
                  command == CatalogProductCommand.publish
              ? await dio.patch<Map<String, dynamic>>(
                  path,
                  data: wire,
                  options: options,
                )
              : await dio.post<Map<String, dynamic>>(
                  path,
                  data: wire,
                  options: options,
                );
          return response.data;
        },
        cache: (row, wire) {
          _checkProductPending(store, company);
          final currentOwner = store.get('company', company);
          if ((currentOwner?['functional_currency'] ??
                  currentOwner?['currency']) !=
              currency) {
            throw StateError('catalogue_product_currency_context_changed');
          }
          // Do not overwrite metadata with an invented optimistic receipt.
          if (command == CatalogProductCommand.price) {
            if (db.hasOutstandingSyncOperation(
              'admin_price',
              '$company:$target',
            )) {
              throw StateError('catalogue_product_pending_requires_review');
            }
            store.put(
              type: 'admin_price',
              id: '$company:$target',
              payload: {
                ...row,
                'id': '$company:$target',
                'company_id': company,
                'variant_id': target,
                'amount_minor': row['amountMinor'],
              },
            );
            final savedPrice = store.get('admin_price', '$company:$target');
            if (savedPrice?['variant_id'] != target ||
                savedPrice?['amount_minor'] != row['amountMinor'] ||
                savedPrice?['currency'] != row['currency'] ||
                savedPrice?['validFrom'] != row['validFrom']) {
              throw StateError('catalogue_price_cache_readback_failed');
            }
          } else {
            final id = command == CatalogProductCommand.create
                ? row['id'] as String
                : target!;
            final existing = store.get('admin_product', '$company:$id') ?? {};
            if (existing.isNotEmpty) _assertRowScope(company, existing);
            final projection = <String, dynamic>{
              ...existing,
              ...wire,
              ...row,
              'id': id,
              'company_id': company,
            };
            for (final field in {
              'categoryId': 'category_id',
              'nameAr': 'name_ar',
              'nameEn': 'name_en',
              'descriptionAr': 'description_ar',
            }.entries) {
              if (wire.containsKey(field.key)) {
                projection[field.value] = wire[field.key];
              }
            }
            store.put(
              type: 'admin_product',
              id: '$company:$id',
              payload: projection,
            );
            if (!_sameProductValue(
              store.get('admin_product', '$company:$id'),
              projection,
            )) {
              throw StateError('catalogue_product_cache_readback_failed');
            }
          }
        },
      );
    }, isAllowed: current);
  }

  bool _sameProductValue(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.keys.every(
            (k) => b.containsKey(k) && _sameProductValue(a[k], b[k]),
          );
    }
    if (a is List && b is List) {
      return a.length == b.length &&
          List.generate(
            a.length,
            (i) => i,
          ).every((i) => _sameProductValue(a[i], b[i]));
    }
    return a == b;
  }

  void _checkProductPending(LocalEntityStore store, String company) {
    for (final type in ['admin_product', 'admin_price', 'product']) {
      for (final row in store.list(type)) {
        final scopes = [
          row['company_id'],
          row['companyId'],
          row['_company'],
        ].where((v) => v != null);
        if (scopes.isNotEmpty && scopes.every((v) => v != company)) continue;
        final id = row['id'];
        final key = type == 'admin_product' ? '$company:$id' : '$id';
        if ((row['local_pending'] != null &&
                row['local_pending'] != false &&
                row['local_pending'] != 0) ||
            (id is String &&
                store.database.hasOutstandingSyncOperation(type, key))) {
          throw StateError('catalogue_product_pending_requires_review');
        }
      }
    }
  }
}
