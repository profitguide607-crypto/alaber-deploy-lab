part of 'commerce_repository.dart';

extension CommerceRepositoryHelpers on CommerceRepository {
  String get _commerceApiDestination =>
      requireValidApiBaseUrl(_ref.read(dioProvider).options.baseUrl);
  Future<void> _checkVisitor(
    String capability, {
    String? companyId,
    String screen = 'screen:cart',
  }) async {
    var current = _ref.read(sessionProvider).asData?.value;
    if (current != null && current.isLocalOnly && !current.isGuest) {
      final database = await _ref.read(localDatabaseProvider.future);
      final saved = LocalEntityStore(database).get('session_user', current.id);
      if (saved != null) current = SessionUser.fromJson(saved);
    }
    if (current == null) {
      return; // Remote-auth compatibility: server remains authoritative.
    }
    if (!current.isActive) throw StateError('permission_denied');
    if (!current.isGuest) {
      final company = companyId ?? _ref.read(selectedCompanyProvider);
      if (company == null || !current.hasPermissionFor(company, capability)) {
        throw StateError('permission_denied');
      }
      return;
    }
    final local = LocalEntityStore(
      await _ref.read(localDatabaseProvider.future),
    );
    final fresh = VisitorIdentity(local).session();
    final company = companyId ?? _ref.read(selectedCompanyProvider);
    if (!fresh.isActive ||
        company == null ||
        !fresh.hasPermissionFor(
          company,
          capability == 'orders:write' ? 'orders:create' : capability,
        ) ||
        !fresh.hasPermissionFor(company, screen)) {
      throw StateError('permission_denied');
    }
  }

  static const _commerceEntityTypes = <String>{'cart_line', 'address', 'order'};

  Future<LocalEntityStore> get _local async {
    final local = LocalEntityStore(
      await _ref.read(localDatabaseProvider.future),
    );
    local.migrateLegacyRecords(_commerceEntityTypes);
    return local;
  }

  /// نطاق الحساب المستقر: معرّف الجلسة، وإلا الحساب المثبت على القرص،
  /// وإلا الجهاز. مستخدم واحد بنطاق واحد لا يتغيّر بين تنقل وآخر.
  String _accountId(LocalEntityStore local) {
    final sessionUser = _ref.read(sessionProvider).asData?.value;
    final persisted = local.database
        .syncMetadata('local_session_user_id')
        ?.trim();
    final sessionId = sessionUser?.id.trim();
    if (sessionId != null && sessionId.isNotEmpty) return sessionId;
    if (persisted != null && persisted.isNotEmpty) return persisted;
    return 'device:${local.database.deviceId()}';
  }

  String _scope(
    LocalEntityStore local, {
    String? companyId,
    String? warehouseId,
  }) {
    // الجلسة قد تكون زائراً غير مثبت على القرص؛ حينها تُربط السلة بالجهاز
    // نفسه. لكن حساباً مثبتاً على القرص (local_session_user_id) هو حساب
    // حقيقي مستقر ولا يجوز إسقاطه إلى نطاق الجهاز، وإلا صارت سلة كل
    // المستخدمين على الجهاز نطاقاً واحداً وظهرت سطور حساب في حساب آخر.
    final stableAccount = _accountId(local);
    final company = companyId?.trim().isNotEmpty == true
        ? companyId!.trim()
        : _ref.read(selectedCompanyProvider) ?? '';
    final warehouse = warehouseId?.trim().isNotEmpty == true
        ? warehouseId!.trim()
        : _ref.read(selectedWarehouseProvider) ?? '';
    return 'account=$stableAccount;company=$company;warehouse=$warehouse';
  }

  List<LocalAddressBookEntry> _localAddressEntries(LocalEntityStore local) =>
      localAddressBookView(
        local.database.entityRecords('address'),
        actor: _accountId(local),
        company: _ref.read(selectedCompanyProvider) ?? '',
      );

  String _localAddressScope(LocalEntityStore local) {
    final company = _ref.read(selectedCompanyProvider);
    if (company == null || company.isEmpty) {
      throw StateError('address_company_required');
    }
    return localAddressBookScope(_accountId(local), company);
  }

  String _scopedOperationId(String scope, String operationId) =>
      LocalEntityStore.scopedId(scope, operationId);

  String _scopedId(String scope, String id) =>
      LocalEntityStore.scopedId(scope, id);
  String _op(String prefix) =>
      '$prefix-${DateTime.now().toUtc().microsecondsSinceEpoch}-${Random.secure().nextInt(0x7fffffff).toRadixString(16)}';
  bool _offline(DioException e) =>
      e.type != DioExceptionType.cancel &&
      e.type != DioExceptionType.badCertificate &&
      (e.response == null || (e.response?.statusCode ?? 0) >= 500);
  List<Map<String, dynamic>> _rows(List<dynamic>? rows) => (rows ?? const [])
      .whereType<Map>()
      .map((row) => row.cast<String, dynamic>())
      .toList();

  void _cacheCartRows(
    LocalEntityStore local,
    String scope,
    List<Map<String, dynamic>> rows,
  ) {
    final serverIds = <String>{};
    for (final row in rows) {
      final rawId = row['variant_id'] ?? row['variantId'];
      if (rawId == null) continue;
      final id = rawId.toString();
      serverIds.add(id);
      local.put(
        type: 'cart_line',
        id: id,
        scope: scope,
        payload: {...row, 'variant_id': id},
      );
    }
    for (final cached in local.listScoped('cart_line', scope)) {
      final rawId = cached['variant_id'];
      if (rawId == null) continue;
      final id = rawId.toString();
      final entityId = _scopedId(scope, id);
      if (!serverIds.contains(id) &&
          cached['local_pending'] != true &&
          !local.database.commerceEntityUnsettled('cart_line', entityId)) {
        local.database.deleteEntity('cart_line', entityId);
      }
    }
  }

  Map<String, int>? _cartItemMap(Iterable<Map<String, dynamic>> rows) {
    final result = <String, int>{};
    for (final row in rows) {
      final id = (row['variant_id'] ?? row['variantId'])?.toString();
      final quantity = (row['quantity'] as num?)?.toInt();
      if (id == null ||
          id.isEmpty ||
          quantity == null ||
          quantity < 1 ||
          result.containsKey(id)) {
        return null;
      }
      result[id] = quantity;
    }
    return result;
  }

  bool _matchesReviewedCart(
    Iterable<Map<String, dynamic>> expected,
    Iterable<Map<String, dynamic>> actual,
    String companyId,
    String warehouseId,
  ) {
    final expectedMap = _cartItemMap(expected);
    final actualMap = _cartItemMap(actual);
    if (expectedMap == null ||
        actualMap == null ||
        expectedMap.length != actualMap.length) {
      return false;
    }
    for (final entry in expectedMap.entries) {
      if (actualMap[entry.key] != entry.value) return false;
    }
    return expected.every(
      (item) =>
          item['company_id']?.toString() == companyId &&
          item['warehouse_id']?.toString() == warehouseId,
    );
  }
}
