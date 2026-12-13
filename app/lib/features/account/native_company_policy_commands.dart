part of 'native_identity_import_service.dart';

class NativeCompanyPolicyReview {
  NativeCompanyPolicyReview._(
    this._parent,
    this._snapshot,
    this._current,
    this._base,
    this._first,
    this._second,
    this._preflight,
    this._deltas,
  );
  final NativeIdentityImportReview _parent;
  final NativePolicySnapshot _snapshot;
  final void Function() _current;
  final String _base, _first, _second, _preflight, _deltas;
  List<Map<String, dynamic>> get deltas =>
      List<Map<String, dynamic>>.from(jsonDecode(_deltas) as List);
  bool get mappingsConfigured =>
      jsonDecode(_second)['mappings_configured'] == true;
  int get targetRevision => jsonDecode(_second)['target_revision'] as int;
  bool get isCurrent {
    try {
      _current();
      return true;
    } catch (_) {
      return false;
    }
  }
}

extension NativeCompanyPolicyCommands on NativeIdentityImporter {
  Future<NativeCompanyPolicyReview> previewCompanyPolicy(
    NativeIdentityImportReview parent,
  ) => _work(() async {
    discardReconciliationPreview();
    if (!identical(_review, parent) ||
        parent.definitions == null ||
        parent.permissions != null) {
      throw StateError('native_company_policy_fresh_review_required');
    }
    await _reconcileCurrent(parent);
    final db = await ref.read(localDatabaseProvider.future),
        company = ref.read(selectedCompanyProvider);
    if (company == null) {
      throw StateError('native_company_policy_company_required');
    }
    final store = LocalEntityStore(db),
        snapshot = nativePolicySnapshot(LocalEntityStore(db), company);
    final base = <String, dynamic>{
      'workspaceId': parent.workspaceId,
      'ownerId': parent.ownerId,
      'identity': parent._payload,
      'identityRequestHash': parent.requestHash,
      'companyId': company,
      'source': snapshot.source,
      'sourceHasHistory': snapshot.hasHistory,
      'challenge': List.generate(
        32,
        (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join(),
    };
    Map<String, dynamic>? first;
    void current() {
      parent._assert();
      if (ref.read(selectedCompanyProvider) != company ||
          nativePolicySnapshot(store, company).fingerprint !=
              snapshot.fingerprint ||
          (first != null &&
              DateTime.now().millisecondsSinceEpoch >= first['expires_at'])) {
        throw StateError('native_company_policy_source_changed');
      }
    }

    Future<Map<String, dynamic>> send(
      String phase, [
      Map<String, dynamic> extra = const {},
    ]) async {
      current();
      await _reconcileCurrent(parent);
      current();
      final result = await ref.read(nativeHostProcessProvider).importIdentity({
        'protocol': 'native-company-policy-$phase-v1',
        ...base,
        ...extra,
      }, assertCurrent: current);
      current();
      await _reconcileCurrent(parent);
      current();
      return result;
    }

    first = await send('review1');
    _policyToken(first, base, 'review1');
    if (first['reviewer'] !=
        'native-company-policy-source-and-account-contract-v1') {
      throw StateError('native_company_policy_source_review_invalid');
    }
    final second = await send('review2', {'review1': first});
    _policyToken(second, base, 'review2');
    if (second['source_hash'] != first['source_hash'] ||
        second['review1_proof'] != first['proof'] ||
        second['expires_at'] != first['expires_at'] ||
        second['reviewer'] !=
            'native-company-policy-canonical-target-and-history-v1' ||
        !_accountKeyHex(second['target_hash']) ||
        second['target_revision'] is! int ||
        second['target_revision'] < 0 ||
        second['source_revision'] != snapshot.source['revision'] ||
        second['changed_count'] is! int ||
        second['changed_count'] < 1 ||
        second['mappings_configured'] is! bool ||
        second['mappings_partial'] is! bool ||
        second['review_bytes'] is! int ||
        second['review_bytes'] < 1 ||
        second['review_bytes'] > 128 * 1024 ||
        second['review_chunks'] is! int ||
        second['review_chunks'] != (second['review_bytes'] + 4095) ~/ 4096 ||
        second['review_chunk_bytes'] != 4096 ||
        !_accountKeyHex(second['review_hash'])) {
      throw StateError('native_company_policy_target_review_invalid');
    }
    final bytes = <int>[];
    for (var i = 0; i < second['review_chunks']; i++) {
      final page = await send('review-page', {
        'review1': first,
        'review2': second,
        'chunkIndex': i,
      });
      _policyToken(page, base, 'review-page');
      if (page['source_hash'] != first['source_hash'] ||
          page['target_hash'] != second['target_hash'] ||
          page['expires_at'] != first['expires_at'] ||
          page['review_hash'] != second['review_hash'] ||
          page['review_bytes'] != second['review_bytes'] ||
          page['total_chunks'] != second['review_chunks'] ||
          page['chunk_index'] != i ||
          page['chunk_base64'] is! String ||
          page['chunk_base64'].length > 5464) {
        throw StateError('native_company_policy_page_invalid');
      }
      final part = base64Decode(page['chunk_base64'] as String);
      if (part.isEmpty ||
          part.length > 4096 ||
          base64Encode(part) != page['chunk_base64'] ||
          sha256.convert(part).toString() != page['chunk_hash']) {
        throw StateError('native_company_policy_page_invalid');
      }
      bytes.addAll(part);
      if (bytes.length > second['review_bytes']) {
        throw StateError('native_company_policy_page_invalid');
      }
    }
    if (bytes.length != second['review_bytes'] ||
        sha256.convert(bytes).toString() != second['review_hash']) {
      throw StateError('native_company_policy_review_invalid');
    }
    final deltas = jsonDecode(utf8.decode(bytes)) as List;
    final fields = <String>{};
    if (deltas.length != second['changed_count']) {
      throw StateError('native_company_policy_delta_invalid');
    }
    for (final d in deltas) {
      if (d is! Map ||
          d.length != 4 ||
          d.keys.any(
            (k) => !['company_id', 'field', 'before', 'after'].contains(k),
          ) ||
          d['company_id'] != company ||
          d['field'] is! String ||
          !fields.add(d['field'] as String) ||
          ![
            ...nativePolicyFiscalFields,
            ...nativePolicyMappingFields,
            'source_revision',
          ].contains(d['field']) ||
          nativeAccountKeyHash(d['before']) ==
              nativeAccountKeyHash(d['after']) ||
          nativeAccountKeyHash(d['after']) !=
              nativeAccountKeyHash(
                d['field'] == 'source_revision'
                    ? snapshot.source['revision']
                    : snapshot.source[d['field']],
              )) {
        throw StateError('native_company_policy_delta_invalid');
      }
    }
    final preflight = await send('prepare', {
      'review1': first,
      'review2': second,
    });
    _policyToken(preflight, base, 'prepare');
    if (preflight['source_hash'] != first['source_hash'] ||
        preflight['target_hash'] != second['target_hash'] ||
        preflight['target_revision'] != second['target_revision'] ||
        preflight['review1_proof'] != first['proof'] ||
        preflight['review2_proof'] != second['proof'] ||
        preflight['expires_at'] != first['expires_at'] ||
        !_accountKeyHex(preflight['nonce']) ||
        preflight['technical_preflight_only'] != true ||
        preflight['human_approval_recorded'] != false ||
        preflight['owner_confirmations_required'] != 1) {
      throw StateError('native_company_policy_preflight_invalid');
    }
    final result = NativeCompanyPolicyReview._(
      parent,
      snapshot,
      current,
      jsonEncode(base),
      jsonEncode(first),
      jsonEncode(second),
      jsonEncode(preflight),
      jsonEncode(deltas),
    );
    _companyPolicyReview = result;
    return result;
  });

  Future<Map<String, dynamic>> confirmCompanyPolicy(
    NativeCompanyPolicyReview review,
  ) => _work(() async {
    if (!identical(_companyPolicyReview, review) ||
        !identical(_review, review._parent) ||
        !review.isCurrent) {
      throw StateError('native_company_policy_fresh_consent_required');
    }
    discardReconciliationPreview();
    _review = null;
    final parent = review._parent;
    review._current();
    await _reconcileCurrent(parent);
    review._current();
    final base = Map<String, dynamic>.from(jsonDecode(review._base) as Map),
        first = jsonDecode(review._first),
        second = jsonDecode(review._second),
        preflight = jsonDecode(review._preflight);
    final command = <String, dynamic>{
      'protocol': 'native-company-policy-commit-v1',
      ...base,
      'review1': first,
      'review2': second,
      'preflight': preflight,
      'approved': true,
    };
    final receipt = await ref
        .read(nativeHostProcessProvider)
        .importIdentity(command, assertCurrent: review._current);
    review._current();
    await _reconcileCurrent(parent);
    review._current();
    _policyCommon(receipt, base, 'commit');
    final commandHash = nativeAccountKeyHash(command);
    if (receipt['source_hash'] != first['source_hash'] ||
        receipt['target_hash'] != second['target_hash'] ||
        receipt['review1_proof'] != first['proof'] ||
        receipt['review2_proof'] != second['proof'] ||
        receipt['preflight_proof'] != preflight['proof'] ||
        receipt['command_hash'] != commandHash ||
        receipt['operation_id'] != 'native-company-policy-$commandHash' ||
        receipt['source_revision'] != review._snapshot.source['revision'] ||
        receipt['target_revision'] != review.targetRevision + 1 ||
        receipt['changed_count'] != review.deltas.length ||
        receipt['mappings_configured'] != review.mappingsConfigured ||
        receipt['owner_confirmations_required'] != 1 ||
        receipt['policy_reconciled'] != true) {
      throw StateError('native_company_policy_receipt_unconfirmed');
    }
    return Map.unmodifiable(receipt);
  });
}

void _policyCommon(
  Map<String, dynamic> value,
  Map<String, dynamic> base,
  String phase,
) {
  if (utf8.encode(jsonEncode(value)).length > 8192 ||
      value['protocol'] != 'native-company-policy-$phase-v1' ||
      value['workspace_id'] != base['workspaceId'] ||
      value['company_id'] != base['companyId'] ||
      value['owner_user_id'] != base['ownerId'] ||
      value['identity_request_hash'] != base['identityRequestHash'] ||
      value['source_payload_hash'] != nativeAccountKeyHash(base['source']) ||
      value['source_has_history'] != base['sourceHasHistory'] ||
      value['challenge'] != base['challenge'] ||
      !_accountKeyHex(value['source_hash']) ||
      value['grants_permissions'] != false ||
      value['business_data_imported'] != false ||
      value['authority_activated'] != false) {
    throw StateError('native_company_policy_response_invalid');
  }
}

void _policyToken(
  Map<String, dynamic> value,
  Map<String, dynamic> base,
  String phase,
) {
  _policyCommon(value, base, phase);
  final expires = value['expires_at'],
      now = DateTime.now().millisecondsSinceEpoch;
  if (!_accountKeyHex(value['proof']) ||
      expires is! int ||
      expires <= now ||
      expires > now + 120000) {
    throw StateError('native_company_policy_proof_invalid');
  }
}
