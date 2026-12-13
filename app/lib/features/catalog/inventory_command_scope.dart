part of 'inventory_admin_repository.dart';

extension _InventoryCommandScope on InventoryAdminRepository {
  Future<Map<String, dynamic>> _inventoryWork(
    String company,
    String warehouse,
    Map<String, dynamic> input,
    String key, {
    String? variant,
    required bool receipt,
  }) {
    final wire = Map<String, dynamic>.from(
      jsonDecode(jsonEncode(input)) as Map,
    );
    final actor = _ref.read(sessionProvider).asData?.value;
    final db = _ref.read(localDatabaseProvider).asData?.value;
    final network = _ref.read(networkSettingsProvider);
    final dio = _ref.read(dioProvider);
    final base = normalizeApiBaseUrl(dio.options.baseUrl);
    bool current() {
      try {
        return actor != null &&
            db != null &&
            actor.isActive &&
            !actor.isGuest &&
            !actor.mustChangePassword &&
            actor.hasPermissionFor(company, 'inventory:write') &&
            !_ref.read(localDatabaseProvider).isLoading &&
            !_ref.read(sessionProvider).isLoading &&
            !_ref.read(localDatabaseProvider).hasError &&
            !_ref.read(sessionProvider).hasError &&
            identical(db, _ref.read(localDatabaseProvider).asData?.value) &&
            identical(actor, _ref.read(sessionProvider).asData?.value) &&
            identical(dio, _ref.read(dioProvider)) &&
            identical(network, _ref.read(networkSettingsProvider)) &&
            _ref.read(selectedCompanyProvider) == company &&
            base != null &&
            base == normalizeApiBaseUrl(dio.options.baseUrl);
      } catch (_) {
        return false;
      }
    }

    if (!current() ||
        key.length < 16 ||
        key.length > 128 ||
        warehouse.trim().isEmpty ||
        (!receipt && (variant == null || variant.trim().isEmpty))) {
      return Future.error(StateError('inventory_command_context_required'));
    }
    return runRepositoryWork(_ref, () async {
      final local = OfflineRepositorySupport(db!);
      final companyRow = local.store.get('company', company);
      final warehouseRow = local.store
          .list('warehouse')
          .where(
            (r) =>
                r['id'] == warehouse &&
                (r['company_id'] ?? r['companyId']) == company,
          )
          .toList();
      final currency =
          companyRow?['functional_currency'] ?? companyRow?['currency'];
      if (companyRow?['id'] != company ||
          currency is! String ||
          currency.isEmpty ||
          warehouseRow.length != 1 ||
          [false, 0].contains(warehouseRow.single['is_active'])) {
        throw StateError('inventory_command_scope_unverified');
      }
      if (_isLocalOnly(local, company)) {
        await _ref
            .read(localFinancialReportsProvider)
            .authorize(company, permission: 'inventory:write');
      } else if (actor!.isLocalOnly || !network.allowsNetwork) {
        throw StateError('inventory_online_authority_required');
      }
      if (!current()) throw StateError('inventory_command_context_changed');
      void verify(Map<String, dynamic> row) {
        if (!current()) throw StateError('inventory_command_context_changed');
        InventoryCommandReply.verify(
          row,
          company: company,
          warehouse: warehouse,
          variant: variant,
          currency: currency,
          receipt: receipt,
          data: wire,
          key: key,
        );
      }

      final reservation = InventoryAttemptBarrier.reservation(
        company: company,
        warehouse: warehouse,
        actor: actor!.id,
        key: key,
        currency: currency,
        base: base!,
        receipt: receipt,
        variant: variant,
        data: wire,
      );
      // Commit a safety barrier BEFORE any remote await. A crash, denied send,
      // unknown reply or local draft leaves it intact. No retry/clear action.
      db.transaction(() {
        if (!current()) throw StateError('inventory_command_context_changed');
        if (_needsInventoryReview(local, company, warehouse) ||
            local.store.get(
                  InventoryAttemptBarrier.type,
                  InventoryAttemptBarrier.recordId(company, key),
                ) !=
                null) {
          throw StateError('inventory_original_attempt_requires_review');
        }
        _writeInventoryBarrier(local, reservation);
      });
      if (!current()) throw StateError('inventory_command_context_changed');
      final row = receipt
          ? await _receiveStockRaw(company, warehouse, wire, key, verify)
          : await _adjustStockRaw(
              company,
              warehouse,
              variant!,
              wire,
              key,
              verify,
            );
      verify(row);
      final outcome = InventoryCommandReply.verify(
        row,
        company: company,
        warehouse: warehouse,
        variant: variant,
        currency: currency,
        receipt: receipt,
        data: wire,
        key: key,
      );
      if (outcome == InventoryCommandOutcome.posted) {
        db.transaction(() {
          if (!current()) throw StateError('inventory_command_context_changed');
          InventoryAttemptBarrier.verifyReadback(
            reservation,
            local.store.get(
              InventoryAttemptBarrier.type,
              InventoryAttemptBarrier.recordId(company, key),
            ),
          );
          _writeInventoryBarrier(local, {
            ...reservation,
            'status': 'response_verified',
            'receipt_id': row['id'],
          });
        });
      }
      return row;
    }, isAllowed: current);
  }
}
