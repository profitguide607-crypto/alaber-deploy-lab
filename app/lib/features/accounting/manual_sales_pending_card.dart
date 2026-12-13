import 'package:flutter/material.dart';

Widget manualSalesPendingCard(
  Map<String, dynamic> row,
  void Function(String key)? retry,
) {
  final status = row['sync_status']?.toString() ?? 'pending';
  final key = row['idempotencyKey']?.toString();
  final lines = row['lines'] is List ? row['lines'] as List : const [];
  final settlement = row['paymentMethod'] == 'cash' ? 'نقدي' : 'آجل';
  final state = switch (status) {
    'sending' => 'جارٍ الإصدار',
    'failed' => 'بانتظار الإكمال',
    'dead_letter' => 'بانتظار الإكمال',
    _ => 'بانتظار الإكمال',
  };
  return Card(
    child: ListTile(
      leading: const Icon(Icons.receipt_long_outlined),
      title: Text(
        '${row['customerName'] ?? row['customerId']} · ${lines.length} بند · $settlement',
      ),
      subtitle: Text(state),
      trailing: status == 'dead_letter' && key != null
          ? TextButton(
              onPressed: retry == null ? null : () => retry(key),
              child: const Text('إكمال'),
            )
          : null,
    ),
  );
}
