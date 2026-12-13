part of 'local_sales_accounting.dart';

extension LocalReturnInspection on LocalSalesAccounting {
  Map<String, dynamic> inspectSalesReturn({
    required String company,
    required String returnId,
    required String warehouseId,
    required Map<String, String> conditions,
    required String note,
    required String actor,
  }) => store.database.transaction(() {
    final id = '$company:$returnId';
    final row = store.get('sales_return', id);
    if (row == null ||
        row['company_id'] != company ||
        row['warehouse_id'] != warehouseId ||
        actor.trim().isEmpty) {
      throw StateError('sales_return_warehouse_invalid');
    }
    if (row['status'] != 'awaiting_warehouse') {
      throw StateError('sales_return_not_pending');
    }
    final classified = SalesReturnInspection.validate(
      lines: (row['lines'] as List).whereType<Map>(),
      classifications: conditions,
      note: note,
    );
    final revision = number(row['inspection_revision'] ?? 0);
    if (revision < 0 || revision >= 9007199254740991) {
      throw StateError('sales_return_inspection_revision_invalid');
    }
    final evidence = {
      'conditions': classified,
      'note': note.trim(),
      'actor_id': actor,
      'inspected_at': DateTime.now().toUtc().toIso8601String(),
      'revision': revision + 1,
    };
    final updated = {
      ...row,
      'inspection': evidence,
      'inspection_revision': revision + 1,
    };
    final auditId = 'return-inspection:$id:${revision + 1}';
    if (store.get('audit_event', auditId) != null) {
      throw StateError('sales_return_inspection_revision_invalid');
    }
    store.put(type: 'sales_return', id: id, payload: updated);
    store.put(
      type: 'audit_event',
      id: auditId,
      payload: {
        'id': auditId,
        'company_id': company,
        'return_id': returnId,
        'warehouse_id': warehouseId,
        'action': 'sales_return_inspected',
        ...evidence,
        'financial_posting': false,
        'stock_movement': false,
      },
    );
    return updated;
  });
}
