part of 'native_identity_import_service.dart';

class NativeDefinitionReconcileReview {
  NativeDefinitionReconcileReview._(
    this._parent,
    this._base,
    this._preview,
    this._deltas,
    this.changedRecords,
  );
  final NativeIdentityImportReview _parent;
  final String _base, _preview, _deltas;
  final int changedRecords;
  List<Map<String, dynamic>> get deltas =>
      List<Map<String, dynamic>>.from(jsonDecode(_deltas) as List);
  bool get isCurrent =>
      _parent.isCurrent &&
      DateTime.now().millisecondsSinceEpoch <
          (jsonDecode(_preview)['expires_at'] as int);
  Map<String, dynamic> get _command => {
    ...Map<String, dynamic>.from(jsonDecode(_base) as Map),
    'protocol': 'native-definition-reconcile-commit-v1',
    'preview': jsonDecode(_preview),
    'confirmed': true,
  };
}

extension NativeDefinitionReconciliation on NativeIdentityImporter {
  Future<NativeDefinitionReconcileReview> previewDefinitionReconciliation(
    NativeIdentityImportReview parent,
  ) => _work(() async {
    discardReconciliationPreview();
    if (!identical(_review, parent) ||
        parent.definitions == null ||
        parent.permissions != null) {
      throw StateError('native_definition_fresh_review_required');
    }
    await _reconcileCurrent(parent);
    final transfer = parent.definitions!,
        process = ref.read(nativeHostProcessProvider);
    final base =
        <String, dynamic>{
            ...transfer.commit,
            'identity': parent._payload,
            'transferId': 'native-definition-reconcile-${transfer.hash}',
          }
          ..remove('protocol')
          ..remove('confirmed');
    Future<Map<String, dynamic>> send(Map<String, dynamic> command) async {
      await _reconcileCurrent(parent);
      final result = await process.importIdentity(
        command,
        assertCurrent: parent._assert,
      );
      await _reconcileCurrent(parent);
      if (result['protocol'] != command['protocol'] ||
          result['workspace_id'] != parent.workspaceId ||
          result['owner_user_id'] != parent.ownerId ||
          result['transfer_id'] != base['transferId'] ||
          result['manifest_hash'] != transfer.hash ||
          result['authority_activated'] != false) {
        throw StateError('native_definition_reconcile_scope_invalid');
      }
      return result;
    }

    final status = await send({
      ...base,
      'protocol': 'native-definition-reconcile-status-v1',
    });
    if (status['total_chunks'] != transfer.chunkCount ||
        status['received_indices'] is! List) {
      throw StateError('native_definition_reconcile_status_invalid');
    }
    final received = status['received_indices'] as List;
    if (received.any((v) => v is! int || v < 0 || v >= transfer.chunkCount) ||
        received.toSet().length != received.length) {
      throw StateError('native_definition_reconcile_status_invalid');
    }
    for (var index = 0; index < transfer.chunkCount; index++) {
      if (received.contains(index)) continue;
      final chunk = transfer.chunk(index);
      final ack = await send({
        ...base,
        'protocol': 'native-definition-reconcile-chunk-v1',
        'chunkIndex': index,
        'chunkHash': chunk['chunkHash'],
        'chunkBase64': chunk['chunkBase64'],
      });
      if (ack['chunk_index'] != index ||
          ack['chunk_hash'] != chunk['chunkHash'] ||
          ack['staged'] != true ||
          ack['canonical_committed'] != false) {
        throw StateError('native_definition_reconcile_chunk_invalid');
      }
    }
    final challenge = List.generate(
      32,
      (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final command = {
      ...base,
      'protocol': 'native-definition-reconcile-preview-v1',
      'challenge': challenge,
    };
    final value = await send(command);
    bool hex(dynamic v) => v is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(v);
    if (value['identity_request_hash'] != parent.requestHash ||
        value['challenge'] != challenge ||
        !hex(value['target_hash']) ||
        !hex(value['proof']) ||
        value['grants_permissions'] != false ||
        value['business_data_imported'] != false ||
        value['expires_at'] is! int ||
        (value['expires_at'] as int) <= DateTime.now().millisecondsSinceEpoch ||
        (value['expires_at'] as int) >
            DateTime.now().millisecondsSinceEpoch + 90000 ||
        !hex(value['review_hash']) ||
        value['review_bytes'] is! int ||
        (value['review_bytes'] as int) < 2 ||
        (value['review_bytes'] as int) > 64 * 1024 * 1024 ||
        value['review_chunks'] !=
            ((value['review_bytes'] as int) + 4095) ~/ 4096) {
      throw StateError('native_definition_reconcile_preview_invalid');
    }
    final bytes = <int>[];
    for (var index = 0; index < (value['review_chunks'] as int); index++) {
      final chunk = await send({
        ...command,
        'protocol': 'native-definition-reconcile-review-v1',
        'preview': value,
        'chunkIndex': index,
      });
      if (chunk['target_hash'] != value['target_hash'] ||
          chunk['review_hash'] != value['review_hash'] ||
          chunk['chunk_index'] != index ||
          chunk['total_chunks'] != value['review_chunks'] ||
          chunk['chunk_base64'] is! String) {
        throw StateError('native_definition_reconcile_review_invalid');
      }
      final part = base64Decode(chunk['chunk_base64'] as String);
      if (part.isEmpty ||
          part.length > 4096 ||
          base64Encode(part) != chunk['chunk_base64'] ||
          sha256.convert(part).toString() != chunk['chunk_hash'] ||
          bytes.length + part.length > (value['review_bytes'] as int)) {
        throw StateError('native_definition_reconcile_review_invalid');
      }
      bytes.addAll(part);
    }
    if (bytes.length != value['review_bytes'] ||
        sha256.convert(bytes).toString() != value['review_hash']) {
      throw StateError('native_definition_reconcile_review_invalid');
    }
    final deltas = jsonDecode(utf8.decode(bytes));
    if (deltas is! List || value['changed_record_count'] != deltas.length) {
      throw StateError('native_definition_reconcile_preview_invalid');
    }
    final seen = <String>{};
    for (final delta in deltas) {
      if (delta is! Map ||
          jsonEncode(delta.keys.toList()..sort()) !=
              jsonEncode([
                'action',
                'company_id',
                'fields',
                'id',
                'kind',
                'name_ar',
                'name_en',
              ]) ||
          ![
            'companies',
            'accounts',
            'costCenters',
            'warehouses',
          ].contains(delta['kind']) ||
          !['insert', 'update'].contains(delta['action']) ||
          delta['id'] is! String ||
          !seen.add('${delta['kind']}:${delta['id']}') ||
          delta['fields'] is! List ||
          (delta['fields'] as List).isEmpty) {
        throw StateError('native_definition_reconcile_delta_invalid');
      }
      final rows = (transfer.manifest[delta['kind']] ?? []) as List;
      final matches = rows.where((r) => r['id'] == delta['id']);
      if (matches.length != 1) {
        throw StateError('native_definition_reconcile_source_invalid');
      }
      final source = Map<String, dynamic>.from(matches.single as Map);
      if (delta['name_ar'] != source['nameAr'] ||
          delta['name_en'] != source['nameEn'] ||
          delta['company_id'] != (source['companyId'] ?? source['id'])) {
        throw StateError('native_definition_reconcile_source_invalid');
      }
      final allowed = delta['action'] == 'insert'
          ? source.keys.toSet().difference({'source', 'id', 'companyId'})
          : <String>{
              'nameAr',
              'nameEn',
              if (delta['kind'] == 'accounts') 'currencies',
              if (delta['kind'] == 'warehouses') 'costCenterId',
            };
      final fields = <String>{};
      for (final field in delta['fields'] as List) {
        if (field is! Map ||
            jsonEncode(field.keys.toList()..sort()) !=
                jsonEncode(['after', 'before', 'field']) ||
            field['field'] is! String ||
            !allowed.contains(field['field']) ||
            !fields.add(field['field'] as String) ||
            jsonEncode(field['after']) !=
                jsonEncode(
                  field['field'] == 'currencies'
                      ? ([...(source['currencies'] as List)]..sort())
                      : source[field['field']],
                ) ||
            (delta['action'] == 'insert' && field['before'] != null) ||
            (delta['action'] == 'update' &&
                jsonEncode(field['before']) == jsonEncode(field['after']))) {
          throw StateError('native_definition_reconcile_field_invalid');
        }
        if (delta['action'] == 'update') {
          final before = field['before'];
          if (field['field'] == 'currencies') {
            if (before is! List ||
                before.any(
                  (v) => v is! String || !RegExp(r'^[A-Z]{3}$').hasMatch(v),
                ) ||
                before.toSet().length != before.length ||
                before.any((v) => !(field['after'] as List).contains(v))) {
              throw StateError('native_definition_reconcile_currency_invalid');
            }
          } else if (field['field'] == 'costCenterId') {
            if (before != null || field['after'] is! String) {
              throw StateError('native_definition_reconcile_field_invalid');
            }
          } else if (before is! String || before.length > 240) {
            throw StateError('native_definition_reconcile_field_invalid');
          }
        }
      }
      if (delta['action'] == 'insert' && fields.length != allowed.length) {
        throw StateError('native_definition_reconcile_field_invalid');
      }
    }
    final review = NativeDefinitionReconcileReview._(
      parent,
      jsonEncode(command),
      jsonEncode(value),
      jsonEncode(deltas),
      value['changed_record_count'] as int,
    );
    _definitionReconciliation = review;
    return review;
  });

  Future<Map<String, dynamic>> confirmDefinitionReconciliation(
    NativeDefinitionReconcileReview review,
  ) => _work(() async {
    if (!identical(_definitionReconciliation, review) ||
        !identical(_review, review._parent) ||
        !review.isCurrent ||
        review.changedRecords == 0) {
      throw StateError('native_definition_fresh_reconciliation_required');
    }
    discardReconciliationPreview();
    _review = null;
    final parent = review._parent;
    await _reconcileCurrent(parent);
    final command = review._command,
        result = await ref
            .read(nativeHostProcessProvider)
            .importIdentity(command, assertCurrent: parent._assert);
    await _reconcileCurrent(parent);
    final hash = sha256.convert(utf8.encode(jsonEncode(command))).toString(),
        p = jsonDecode(review._preview);
    if (result['protocol'] != command['protocol'] ||
        result['workspace_id'] != parent.workspaceId ||
        result['owner_user_id'] != parent.ownerId ||
        result['identity_request_hash'] != parent.requestHash ||
        result['transfer_id'] != command['transferId'] ||
        result['manifest_hash'] != command['manifestHash'] ||
        result['challenge'] != command['challenge'] ||
        result['target_hash'] != p['target_hash'] ||
        result['command_hash'] != hash ||
        result['operation_id'] != 'native-definition-reconcile-$hash' ||
        result['changed_record_count'] != review.changedRecords ||
        result['review_hash'] != p['review_hash'] ||
        result['review_bytes'] != p['review_bytes'] ||
        result['review_chunks'] != p['review_chunks'] ||
        result['definitions_reconciled'] != true ||
        result['grants_permissions'] != false ||
        result['authority_activated'] != false ||
        result['business_data_imported'] != false) {
      throw StateError('native_definition_reconcile_receipt_invalid');
    }
    return Map.unmodifiable(result);
  });
}
