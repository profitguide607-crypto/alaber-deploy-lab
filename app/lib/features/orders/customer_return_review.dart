import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'customer_return_repository.dart';
import 'package:app/core/widgets/status_snack.dart';

String returnRequestStateLabel(Object? state) => switch (state) {
  'reviewing' => 'تحت المراجعة',
  'rejected' => 'مرفوض مع توضيح السبب',
  'fulfilled' => 'تمت المعالجة بمستند مرتجع معتمد',
  _ => 'بانتظار المراجعة',
};

class CustomerReturnReview extends ConsumerWidget {
  const CustomerReturnReview({required this.row, super.key});
  final Map<String, dynamic> row;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).asData?.value,
        c = ref.watch(selectedCompanyProvider);
    final allowed =
        user != null &&
        c == row['company_id'] &&
        !user.isGuest &&
        user.isActive &&
        !user.mustChangePassword &&
        user.hasPermissionFor(c!, 'orders:write') &&
        user.hasPermissionFor(c, 'orders:read:any') &&
        user.hasPermissionFor(c, 'screen:order-management');
    return ListTile(
      title: Text('${row['reason']}'),
      subtitle: Text(
        '${returnRequestStateLabel(row['state'])}\n${row['decision_note'] ?? ''}',
      ),
      trailing: allowed && !['fulfilled', 'rejected'].contains(row['state'])
          ? IconButton(
              tooltip: 'مراجعة طلب الإرجاع',
              icon: const Icon(Icons.fact_check_outlined),
              onPressed: () => _review(context, ref),
            )
          : null,
    );
  }

  Future<void> _review(BuildContext context, WidgetRef ref) async {
    final original = ref.read(sessionProvider).asData?.value,
        company = ref.read(selectedCompanyProvider);
    final db = ref.read(localDatabaseProvider).asData?.value;
    if (db == null || original == null || company != row['company_id']) return;
    final store = LocalEntityStore(db), local = storeLocal(ref, company!);
    final docs = local
        ? store
              .list('sales_return')
              .where(
                (d) =>
                    d['company_id'] == company &&
                    d['order_id'] == row['order_id'] &&
                    d['status'] == 'posted',
              )
              .toList()
        : <Map<String, dynamic>>[];
    var state = 'reviewing';
    String? document;
    final note = TextEditingController(), remoteDoc = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('مراجعة طلب الإرجاع'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'المراجعة لا تنشئ مردودًا أو سند صرف. لا تغلق الطلب «معالجًا» إلا بربطه بمستند المرتجع المعتمد من نفس الطلب والشركة.',
                ),
                DropdownButtonFormField<String>(
                  initialValue: state,
                  items: [
                    for (final s in ['reviewing', 'rejected', 'fulfilled'])
                      DropdownMenuItem(
                        value: s,
                        child: Text(returnRequestStateLabel(s)),
                      ),
                  ],
                  onChanged: (v) => set(() => state = v ?? state),
                ),
                if (state == 'fulfilled' && local)
                  DropdownButtonFormField<String>(
                    initialValue: document,
                    decoration: const InputDecoration(
                      labelText: 'مستند المرتجع المرحّل',
                    ),
                    items: [
                      for (final d in docs)
                        DropdownMenuItem(
                          value: '${d['id']}',
                          child: Text('${d['return_number'] ?? d['id']}'),
                        ),
                    ],
                    onChanged: (v) => set(() => document = v),
                  ),
                if (state == 'fulfilled' && !local)
                  TextField(
                    controller: remoteDoc,
                    maxLength: 128,
                    decoration: const InputDecoration(
                      labelText: 'معرف مستند المرتجع من شاشة المرتجعات',
                    ),
                  ),
                TextField(
                  controller: note,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظة المراجعة أو سبب الرفض',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (note.text.trim().length >= 3 &&
                    (state != 'fulfilled' ||
                        (local
                            ? document != null
                            : remoteDoc.text.trim().isNotEmpty))) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('حفظ القرار'),
            ),
          ],
        ),
      ),
    );
    final message = note.text.trim(),
        doc = local ? document : remoteDoc.text.trim();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    note.dispose();
    remoteDoc.dispose();
    if (ok != true || !context.mounted) return;
    var result =
        'تعذر حفظ القرار؛ تحقق من الصلاحية وحداثة الطلب ومستند المرتجع.';
    try {
      if (!identical(ref.read(sessionProvider).asData?.value, original) ||
          ref.read(selectedCompanyProvider) != company) {
        throw StateError('return_context_changed');
      }
      await ref.read(returnReviewSubmitProvider)(
        row,
        state,
        message,
        state == 'fulfilled' ? doc : null,
      );
      result = 'حُفظ قرار المراجعة دون إنشاء قيد أو صرف تلقائي.';
    } catch (_) {
      /* retain canonical request; no optimistic success */
    }
    if (context.mounted) {
      showAutoSnack(context, result);
    }
  }

  bool storeLocal(WidgetRef ref, String c) {
    final db = ref.read(localDatabaseProvider).asData?.value;
    if (db == null) return false;
    final company = LocalEntityStore(db).get('company', c);
    return company?['local_only'] == true || company?['local_only'] == 1;
  }
}
