part of 'native_identity_import_service.dart';

class NativeAccountKeyReview {
  NativeAccountKeyReview._(
    this._parent,
    this._base,
    this._first,
    this._second,
    this._preflight,
    this._deltas,
  );
  final NativeIdentityImportReview _parent;
  final String _base, _first, _second, _preflight, _deltas;
  List<Map<String, dynamic>> get deltas =>
      List<Map<String, dynamic>>.from(jsonDecode(_deltas) as List);
  int get changedCount => jsonDecode(_second)['changed_count'] as int;
  bool get isCurrent =>
      _parent.isCurrent &&
      DateTime.now().millisecondsSinceEpoch < jsonDecode(_first)['expires_at'];
}

extension NativeAccountKeyCommands on NativeIdentityImporter {
  Future<NativeAccountKeyReview> previewAccountKeys(
    NativeIdentityImportReview parent,
    Map<String, String> selected,
  ) => _work(() async {
    discardReconciliationPreview();
    if (!identical(_review, parent) || parent.definitions == null) {
      throw StateError('native_account_keys_fresh_review_required');
    }
    await _reconcileCurrent(parent);
    final company = ref.read(selectedCompanyProvider);
    if (company == null) {
      throw StateError('native_account_key_company_required');
    }
    final bindings = nativeAccountKeyBindings(
      parent.definitions!,
      company,
      selected,
    );
    final base = <String, dynamic>{
      'workspaceId': parent.workspaceId,
      'ownerId': parent.ownerId,
      'identity': parent._payload,
      'identityRequestHash': parent.requestHash,
      'bindings': bindings,
      'challenge': List.generate(
        32,
        (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join(),
    };
    Future<Map<String, dynamic>> send(
      String phase, [
      Map<String, dynamic> extra = const {},
    ]) async {
      await _reconcileCurrent(parent);
      final value = await ref.read(nativeHostProcessProvider).importIdentity({
        'protocol': 'native-account-keys-$phase-v1',
        ...base,
        ...extra,
      }, assertCurrent: parent._assert);
      await _reconcileCurrent(parent);
      return value;
    }

    final first = await send('review1');
    _accountKeyToken(first, base, 'review1');
    if (first['reviewer'] != 'source-and-account-contract-v1') {
      throw StateError('native_account_key_source_review_invalid');
    }
    final second = await send('review2', {'review1': first});
    _accountKeyToken(second, base, 'review2');
    if (second['reviewer'] != 'canonical-target-and-unique-key-v1' ||
        second['review1_proof'] != first['proof'] ||
        second['source_hash'] != first['source_hash'] ||
        second['expires_at'] != first['expires_at'] ||
        !_accountKeyHex(second['target_hash']) ||
        second['changed_count'] is! int) {
      throw StateError('native_account_key_target_review_invalid');
    }
    List<dynamic> deltas;
    if (second['deltas'] is List) {
      if (second.containsKey('review_chunks')) {
        throw StateError('native_account_key_review_invalid');
      }
      deltas = second['deltas'] as List;
    } else {
      final length = second['review_bytes'], chunks = second['review_chunks'];
      if (length is! int ||
          length < 1 ||
          length > 1024 * 1024 ||
          chunks is! int ||
          chunks != (length + 4095) ~/ 4096 ||
          second['review_chunk_bytes'] != 4096 ||
          !_accountKeyHex(second['review_hash'])) {
        throw StateError('native_account_key_review_invalid');
      }
      final bytes = <int>[];
      for (var i = 0; i < chunks; i++) {
        final page = await send('review-page', {
          'review1': first,
          'review2': second,
          'chunkIndex': i,
        });
        _accountKeyToken(page, base, 'review-page');
        if (page['target_hash'] != second['target_hash'] ||
            page['source_hash'] != first['source_hash'] ||
            page['expires_at'] != first['expires_at'] ||
            page['review_hash'] != second['review_hash'] ||
            page['review_bytes'] != length ||
            page['total_chunks'] != chunks ||
            page['chunk_index'] != i ||
            page['chunk_base64'] is! String ||
            (page['chunk_base64'] as String).length > 5464) {
          throw StateError('native_account_key_page_invalid');
        }
        final part = base64Decode(page['chunk_base64'] as String);
        if (part.isEmpty ||
            part.length > 4096 ||
            base64Encode(part) != page['chunk_base64'] ||
            sha256.convert(part).toString() != page['chunk_hash']) {
          throw StateError('native_account_key_page_invalid');
        }
        bytes.addAll(part);
        if (bytes.length > length) {
          throw StateError('native_account_key_page_invalid');
        }
      }
      if (bytes.length != length ||
          sha256.convert(bytes).toString() != second['review_hash']) {
        throw StateError('native_account_key_review_invalid');
      }
      deltas = jsonDecode(utf8.decode(bytes)) as List;
    }
    validateNativeAccountKeyDeltas(
      bindings,
      deltas,
      second['changed_count'] as int,
    );
    final preflight = await send('prepare', {
      'review1': first,
      'review2': second,
    });
    _accountKeyToken(preflight, base, 'approval1');
    if (preflight['source_hash'] != first['source_hash'] ||
        preflight['target_hash'] != second['target_hash'] ||
        preflight['review1_proof'] != first['proof'] ||
        preflight['review2_proof'] != second['proof'] ||
        preflight['expires_at'] != first['expires_at'] ||
        !_accountKeyHex(preflight['approval_nonce']) ||
        preflight['technical_preflight_only'] != true ||
        preflight['human_approval_recorded'] != false ||
        preflight['owner_approvals_required'] != 1 ||
        preflight['approval1_recorded'] != true ||
        preflight['canonical_committed'] != false) {
      throw StateError('native_account_key_preflight_invalid');
    }
    final review = NativeAccountKeyReview._(
      parent,
      jsonEncode(base),
      jsonEncode(first),
      jsonEncode(second),
      jsonEncode(preflight),
      jsonEncode(deltas),
    );
    _accountKeyReview = review;
    return review;
  });

  Future<Map<String, dynamic>> confirmAccountKeys(
    NativeAccountKeyReview review,
  ) => _work(() async {
    if (!identical(_accountKeyReview, review) ||
        !identical(_review, review._parent) ||
        !review.isCurrent) {
      throw StateError('native_account_keys_fresh_consent_required');
    }
    discardReconciliationPreview();
    _review = null;
    final parent = review._parent;
    await _reconcileCurrent(parent);
    final base = Map<String, dynamic>.from(jsonDecode(review._base) as Map);
    final first = jsonDecode(review._first),
        second = jsonDecode(review._second),
        preflight = jsonDecode(review._preflight);
    final command = <String, dynamic>{
      'protocol': 'native-account-keys-approval2-v1',
      ...base,
      'review1': first,
      'review2': second,
      'approval1': preflight,
      'approved': true,
    };
    final result = await ref
        .read(nativeHostProcessProvider)
        .importIdentity(command, assertCurrent: parent._assert);
    await _reconcileCurrent(parent);
    final changed = review.deltas
        .where((d) => d['before'] == null)
        .map(
          (d) => {
            'companyId': d['company_id'],
            'accountId': d['account_id'],
            'key': d['key'],
          },
        )
        .toList();
    _accountKeyCommon(result, base, 'approval2');
    if (result['source_hash'] != first['source_hash'] ||
        result['target_hash'] != second['target_hash'] ||
        result['review1_proof'] != first['proof'] ||
        result['review2_proof'] != second['proof'] ||
        result['approval1_proof'] != preflight['proof'] ||
        result['operation_id'] != nativeAccountKeyHash(base['bindings']) ||
        result['approval2_command_hash'] != nativeAccountKeyHash(command) ||
        result['changed_count'] != review.changedCount ||
        result['keys_bound'] != true ||
        result['owner_approvals_required'] != 1 ||
        result['provenance_contract'] != 'changed-rows-only-v1' ||
        jsonEncode(result['bindings']) != jsonEncode(changed)) {
      throw StateError('native_account_key_receipt_invalid');
    }
    return Map.unmodifiable(result);
  });
}

bool _accountKeyHex(Object? value) =>
    value is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(value);
void _accountKeyCommon(
  Map<String, dynamic> value,
  Map<String, dynamic> base,
  String phase,
) {
  if (utf8.encode(jsonEncode(value)).length > 8192 ||
      value['protocol'] != 'native-account-keys-$phase-v1' ||
      value['workspace_id'] != base['workspaceId'] ||
      value['owner_user_id'] != base['ownerId'] ||
      value['identity_request_hash'] != base['identityRequestHash'] ||
      value['binding_hash'] != nativeAccountKeyHash(base['bindings']) ||
      value['challenge'] != base['challenge'] ||
      !_accountKeyHex(value['source_hash']) ||
      value['grants_permissions'] != false ||
      value['business_data_imported'] != false ||
      value['authority_activated'] != false) {
    throw StateError('native_account_key_response_invalid');
  }
}

void _accountKeyToken(
  Map<String, dynamic> value,
  Map<String, dynamic> base,
  String phase,
) {
  _accountKeyCommon(value, base, phase);
  final expires = value['expires_at'],
      now = DateTime.now().millisecondsSinceEpoch;
  if (!_accountKeyHex(value['proof']) ||
      expires is! int ||
      expires <= now ||
      expires > now + 120000) {
    throw StateError('native_account_key_token_invalid');
  }
}
