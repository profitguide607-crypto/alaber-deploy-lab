part of 'native_identity_import_service.dart';

class NativeCompanySettingsReview {
  NativeCompanySettingsReview._(
    this.parent,
    this.snapshot,
    this.current,
    this.base,
    this.first,
    this.second,
    this.preflight,
    this.rawDeltas,
  );
  final NativeIdentityImportReview parent;
  final NativeCompanySettingsSnapshot snapshot;
  final void Function() current;
  final String base, first, second, preflight, rawDeltas;
  String get kind => snapshot.kind;
  List<Map<String, dynamic>> get deltas =>
      List<Map<String, dynamic>>.from(jsonDecode(rawDeltas) as List);
  bool get mediaDeferred =>
      jsonDecode(second)['logo_reference_deferred'] == true;
  bool get isCurrent {
    try {
      current();
      return true;
    } catch (_) {
      return false;
    }
  }
}

extension NativeCompanySettingsCommands on NativeIdentityImporter {
  Future<NativeCompanySettingsReview> previewCompanySettings(
    NativeIdentityImportReview parent,
    String kind,
  ) => _work(() async {
    discardReconciliationPreview();
    if (!identical(_review, parent) ||
        parent.definitions == null ||
        parent.permissions != null) {
      throw StateError('native_company_settings_fresh_review_required');
    }
    await _reconcileCurrent(parent);
    final db = await ref.read(localDatabaseProvider.future),
        company = ref.read(selectedCompanyProvider);
    if (company == null) {
      throw StateError('native_company_settings_company_required');
    }
    final store = LocalEntityStore(db),
        snapshot = nativeCompanySettingsSnapshot(
          LocalEntityStore(db),
          company,
          kind,
        );
    if (snapshot.bytes.isEmpty || snapshot.bytes.length > 64 * 1024 * 1024) {
      throw StateError('native_company_settings_source_bound');
    }
    Map<String, dynamic>? first;
    void current() {
      parent._assert();
      if (ref.read(selectedCompanyProvider) != company ||
          nativeCompanySettingsSnapshot(store, company, kind).context !=
              snapshot.context ||
          (first != null &&
              DateTime.now().millisecondsSinceEpoch >= first['expires_at'])) {
        throw StateError('native_company_settings_source_changed');
      }
    }

    final base = <String, dynamic>{
      'workspaceId': parent.workspaceId,
      'companyId': company,
      'ownerId': parent.ownerId,
      'identity': parent._payload,
      'identityRequestHash': parent.requestHash,
      'kind': kind,
      'transferId': snapshot.transferId,
      'sourceHash': snapshot.hash,
      'totalChunks': snapshot.chunks,
    };
    Future<Map<String, dynamic>> send(
      String phase, [
      Map<String, dynamic> extra = const {},
    ]) async {
      current();
      await _reconcileCurrent(parent);
      current();
      final reply = await ref.read(nativeHostProcessProvider).importIdentity({
        'protocol': 'native-company-settings-$phase-v1',
        ...base,
        ...extra,
      }, assertCurrent: current);
      current();
      await _reconcileCurrent(parent);
      current();
      return reply;
    }

    final status = await send('status');
    if (status['protocol'] != 'native-company-settings-status-v1' ||
        status['workspace_id'] != parent.workspaceId ||
        status['company_id'] != company ||
        status['kind'] != kind ||
        status['source_hash'] != snapshot.hash ||
        status['transfer_id'] != snapshot.transferId ||
        status['canonical_committed'] != false ||
        status['authority_activated'] != false ||
        status['received_indices'] is! List) {
      throw StateError('native_company_settings_status_invalid');
    }
    final received = List<int>.from(status['received_indices'] as List);
    if (received.toSet().length != received.length ||
        received.any((i) => i < 0 || i >= snapshot.chunks)) {
      throw StateError('native_company_settings_status_invalid');
    }
    for (var i = 0; i < snapshot.chunks; i++) {
      if (received.contains(i)) continue;
      final chunk = snapshot.chunk(i), reply = await send('chunk', chunk);
      if (reply['protocol'] != 'native-company-settings-chunk-v1' ||
          reply['workspace_id'] != parent.workspaceId ||
          reply['company_id'] != company ||
          reply['kind'] != kind ||
          reply['source_hash'] != snapshot.hash ||
          reply['chunk_index'] != i ||
          reply['chunk_hash'] != chunk['chunkHash'] ||
          reply['staged'] != true ||
          reply['canonical_committed'] != false ||
          reply['authority_activated'] != false) {
        throw StateError('native_company_settings_stage_invalid');
      }
    }
    base['challenge'] = List.generate(
      32,
      (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    first = await send('review1');
    _settingsToken(first, base, 'review1');
    if (first['reviewer'] !=
        'native-company-settings-original-source-and-ownership-v1') {
      throw StateError('native_company_settings_source_review_invalid');
    }
    final second = await send('review2', {'review1': first});
    _settingsToken(second, base, 'review2');
    if (second['reviewer'] !=
            (kind == 'profile'
                ? 'native-company-settings-profile-canonical-target-v1'
                : 'native-company-settings-tax-canonical-history-v1') ||
        second['definition_hash'] != first['definition_hash'] ||
        second['review1_proof'] != first['proof'] ||
        second['expires_at'] != first['expires_at'] ||
        !_accountKeyHex(second['target_hash']) ||
        second['changed_count'] is! int ||
        second['changed_count'] < 1 ||
        second['review_bytes'] is! int ||
        second['review_bytes'] < 1 ||
        second['review_bytes'] > 64 * 1024 * 1024 ||
        second['review_chunks'] is! int ||
        second['review_chunks'] != (second['review_bytes'] + 4095) ~/ 4096 ||
        second['review_chunk_bytes'] != 4096 ||
        !_accountKeyHex(second['review_hash'])) {
      throw StateError('native_company_settings_target_invalid');
    }
    final bytes = <int>[];
    for (var i = 0; i < second['review_chunks']; i++) {
      final page = await send('review-page', {
        'review1': first,
        'review2': second,
        'chunkIndex': i,
      });
      _settingsToken(page, base, 'review-page');
      if (page['definition_hash'] != first['definition_hash'] ||
          page['target_hash'] != second['target_hash'] ||
          page['expires_at'] != first['expires_at'] ||
          page['review_hash'] != second['review_hash'] ||
          page['review_bytes'] != second['review_bytes'] ||
          page['total_chunks'] != second['review_chunks'] ||
          page['chunk_index'] != i ||
          page['chunk_base64'] is! String ||
          page['chunk_base64'].length > 5464) {
        throw StateError('native_company_settings_page_invalid');
      }
      final part = base64Decode(page['chunk_base64'] as String);
      if (part.isEmpty ||
          part.length > 4096 ||
          base64Encode(part) != page['chunk_base64'] ||
          sha256.convert(part).toString() != page['chunk_hash']) {
        throw StateError('native_company_settings_page_invalid');
      }
      bytes.addAll(part);
      if (bytes.length > second['review_bytes']) {
        throw StateError('native_company_settings_page_invalid');
      }
    }
    if (bytes.length != second['review_bytes'] ||
        sha256.convert(bytes).toString() != second['review_hash']) {
      throw StateError('native_company_settings_review_invalid');
    }
    final deltas = jsonDecode(utf8.decode(bytes)) as List;
    validateCompanySettingsDeltas(
      snapshot,
      deltas,
      second['changed_count'] as int,
    );
    final preflight = await send('prepare', {
      'review1': first,
      'review2': second,
    });
    _settingsToken(preflight, base, 'prepare');
    if (preflight['definition_hash'] != first['definition_hash'] ||
        preflight['review1_proof'] != first['proof'] ||
        preflight['review2_proof'] != second['proof'] ||
        preflight['target_hash'] != second['target_hash'] ||
        preflight['expires_at'] != first['expires_at'] ||
        !_accountKeyHex(preflight['nonce']) ||
        preflight['technical_preflight_only'] != true ||
        preflight['human_approval_recorded'] != false ||
        preflight['owner_confirmations_required'] != 1) {
      throw StateError('native_company_settings_preflight_invalid');
    }
    final result = NativeCompanySettingsReview._(
      parent,
      snapshot,
      current,
      jsonEncode(base),
      jsonEncode(first),
      jsonEncode(second),
      jsonEncode(preflight),
      jsonEncode(deltas),
    );
    _companySettingsReview = result;
    return result;
  });
  Future<Map<String, dynamic>> confirmCompanySettings(
    NativeCompanySettingsReview review,
  ) => _work(() async {
    if (!identical(_companySettingsReview, review) ||
        !identical(_review, review.parent) ||
        !review.isCurrent) {
      throw StateError('native_company_settings_fresh_consent_required');
    }
    discardReconciliationPreview();
    _review = null;
    review.current();
    await _reconcileCurrent(review.parent);
    review.current();
    final base = Map<String, dynamic>.from(jsonDecode(review.base) as Map),
        first = jsonDecode(review.first),
        second = jsonDecode(review.second),
        preflight = jsonDecode(review.preflight);
    final command = <String, dynamic>{
      'protocol': 'native-company-settings-commit-v1',
      ...base,
      'review1': first,
      'review2': second,
      'preflight': preflight,
      'approved': true,
    };
    final receipt = await ref
        .read(nativeHostProcessProvider)
        .importIdentity(command, assertCurrent: review.current);
    review.current();
    await _reconcileCurrent(review.parent);
    review.current();
    _settingsCommon(receipt, base, 'commit');
    final hash = nativeAccountKeyHash(command);
    if (receipt['definition_hash'] != first['definition_hash'] ||
        receipt['operation_id'] != 'native-company-settings-$hash' ||
        receipt['command_hash'] != hash ||
        receipt['target_hash'] != second['target_hash'] ||
        receipt['review1_proof'] != first['proof'] ||
        receipt['review2_proof'] != second['proof'] ||
        receipt['preflight_proof'] != preflight['proof'] ||
        receipt['changed_count'] != review.deltas.length ||
        receipt['settings_reconciled'] != true ||
        receipt['owner_confirmations_required'] != 1) {
      throw StateError('native_company_settings_receipt_unconfirmed');
    }
    for (final key in [
      'definition_company_before_hash',
      'logo_reference_deferred',
      'source_tax_configured',
      'source_rules',
      'source_versions',
    ]) {
      if (receipt[key] != second[key]) {
        throw StateError('native_company_settings_receipt_unconfirmed');
      }
    }
    return Map.unmodifiable(receipt);
  });
}

void _settingsCommon(
  Map<String, dynamic> v,
  Map<String, dynamic> b,
  String phase,
) {
  if (utf8.encode(jsonEncode(v)).length > 8192 ||
      v['protocol'] != 'native-company-settings-$phase-v1' ||
      v['workspace_id'] != b['workspaceId'] ||
      v['company_id'] != b['companyId'] ||
      v['owner_user_id'] != b['ownerId'] ||
      v['identity_request_hash'] != b['identityRequestHash'] ||
      v['kind'] != b['kind'] ||
      v['source_hash'] != b['sourceHash'] ||
      v['transfer_id'] != b['transferId'] ||
      v['challenge'] != b['challenge'] ||
      !_accountKeyHex(v['definition_hash']) ||
      v['grants_permissions'] != false ||
      v['business_data_imported'] != false ||
      v['authority_activated'] != false) {
    throw StateError('native_company_settings_response_invalid');
  }
}

void _settingsToken(
  Map<String, dynamic> v,
  Map<String, dynamic> b,
  String phase,
) {
  _settingsCommon(v, b, phase);
  final expires = v['expires_at'], now = DateTime.now().millisecondsSinceEpoch;
  if (!_accountKeyHex(v['proof']) ||
      expires is! int ||
      expires <= now ||
      expires > now + 120000) {
    throw StateError('native_company_settings_token_invalid');
  }
}
