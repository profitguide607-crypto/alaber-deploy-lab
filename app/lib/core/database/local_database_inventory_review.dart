part of 'local_database.dart';

extension LocalDatabaseInventoryReview on LocalDatabase {
  /// Inspection only: no lease claim, status update, deletion or retry.
  /// No pagination: a conflict/leased/future-due command must not be missed.
  List<Map<String, dynamic>> inventoryUnsettledOperations() => [
    for (final row in _database.select(
      '''SELECT operation_id,entity_type,entity_id,status,payload_json
         FROM sync_operations
         WHERE entity_type IN ('inventory_receipt','inventory_adjustment')
         AND status<>?''',
      [SyncOperationStatus.applied],
    ))
      Map<String, dynamic>.from(row),
  ];
}
