/// Read-only allocation over an already verified supplier monetary chain.
/// This does not post, reinterpret or replace a legacy journal or fingerprint.
abstract final class SupplierFxHistory {
  static Map<String, dynamic> review(List<Map<String, dynamic>> events) {
    var outstanding = BigInt.zero;
    final sources = <String>[], releases = <Map<String, dynamic>>[];
    var sequence = 0;
    for (final e in events) {
      final id = e['id'];
      if (id is! String ||
          id.isEmpty ||
          sources.contains(id) ||
          e['sequence'] != ++sequence) {
        throw StateError('supplier_fx_history_invalid');
      }
      final kind = e['kind'];
      if (kind == 'revaluation') {
        outstanding += _integer(e['fx_difference_minor']);
      } else if (kind == 'purchase_return') {
        final basis = e['return_basis'];
        final evidence = basis is Map
            ? basis['supplier_reclassification_v1']
            : null;
        if (evidence is Map) {
          if (_integer(evidence['outstanding_loss_minor']) != outstanding) {
            throw StateError('supplier_fx_history_invalid');
          }
          outstanding -= _integer(evidence['released_loss_minor']);
        } else if (outstanding != BigInt.zero) {
          throw StateError('supplier_legacy_return_requires_review');
        }
      } else if (kind == 'settlement' || kind == 'settlement_foreign') {
        final amount = _integer(e['foreign_minor']);
        final remaining = _integer(e['remaining_foreign_minor']);
        final before = amount + remaining;
        if (amount <= BigInt.zero ||
            remaining < BigInt.zero ||
            before <= BigInt.zero) {
          throw StateError('supplier_fx_history_invalid');
        }
        final released = remaining == BigInt.zero
            ? outstanding
            : outstanding * amount ~/ before;
        final basis = e['supplier_settlement_reclassification_v1'];
        if (basis != null) {
          if (basis is! Map ||
              _integer(basis['outstanding_loss_minor']) != outstanding ||
              _integer(basis['released_loss_minor']) != released) {
            throw StateError('supplier_fx_history_invalid');
          }
        } else if (released != BigInt.zero) {
          releases.add({
            'source_event_id': id,
            'source_at': e['at'],
            'released_loss_minor': _safe(released),
            'source_event_ids': [...sources],
          });
        }
        outstanding -= released;
      } else {
        throw StateError('supplier_fx_history_invalid');
      }
      sources.add(id);
      _safe(outstanding);
    }
    return {
      'outstanding_loss_minor': _safe(outstanding),
      'legacy_releases': releases,
      'source_event_ids': sources,
    };
  }

  static BigInt _integer(Object? value) {
    if (value is! int || value.abs() > 9007199254740991) {
      throw StateError('supplier_fx_history_invalid');
    }
    return BigInt.from(value);
  }

  static int _safe(BigInt value) {
    if (value.abs() > BigInt.from(9007199254740991)) {
      throw StateError('supplier_fx_history_invalid');
    }
    return value.toInt();
  }
}
