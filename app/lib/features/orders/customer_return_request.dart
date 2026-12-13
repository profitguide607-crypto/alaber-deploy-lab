import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import 'customer_return_repository.dart';
import 'customer_return_review.dart';
import 'package:app/core/widgets/status_snack.dart';
export 'customer_return_repository.dart'
    show
        customerReturnRequestsProvider,
        customerReturnSubmitProvider,
        returnReviewSubmitProvider;

class CustomerReturnRequestPanel extends ConsumerWidget {
  const CustomerReturnRequestPanel({
    required this.order,
    this.staffView = false,
    super.key,
  });
  final Map<String, dynamic> order;
  final bool staffView;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).asData?.value;
    final company = ref.watch(selectedCompanyProvider);
    if (user == null ||
        !user.isActive ||
        user.mustChangePassword ||
        company != order['company_id']) {
      return const SizedBox.shrink();
    }
    final mine = order['owner_account_id'] == user.id;
    final staff =
        (user.isWorkspaceOwner ||
            (!user.isGuest && !user.hasRoleFor(company!, 'customer'))) &&
        user.hasPermissionFor(company!, 'orders:write');
    if ((!staffView && !mine) || (staffView && !staff)) {
      return const SizedBox.shrink();
    }
    if (!staffView &&
        (order['status'] != 'delivered' ||
            order['customer_received_at'] == null)) {
      return const SizedBox.shrink();
    }
    final id = '${order['id']}';
    final requests = ref.watch(customerReturnRequestsProvider(id));
    return requests.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => const SizedBox.shrink(),
      data: (rows) {
        if (staffView) {
          return rows.isEmpty
              ? const SizedBox.shrink()
              : Card(
                  child: Column(
                    children: [
                      const ListTile(
                        title: Text('طلبات إرجاع العميل — بانتظار المراجعة'),
                        subtitle: Text(
                          'طلب استفسار مستقل؛ التنفيذ والفحص والاسترداد من إجراءات المرتجعات القائمة فقط.',
                        ),
                      ),
                      for (final row in rows) CustomerReturnReview(row: row),
                    ],
                  ),
                );
        }
        if (rows.isNotEmpty) {
          return Card(
            child: ListTile(
              leading: const Icon(Icons.assignment_outlined),
              title: Text(returnRequestStateLabel(rows.first['state'])),
              subtitle: Text(
                '${rows.first['decision_note'] ?? 'تقديم الطلب ليس قبولًا للإرجاع أو وعدًا باسترداد مبلغ.'}',
              ),
            ),
          );
        }
        return OutlinedButton.icon(
          icon: const Icon(Icons.assignment_return_outlined),
          label: const Text('تقديم طلب إرجاع بضاعة'),
          onPressed: () async {
            final controller = TextEditingController();
            final original = ref.read(sessionProvider).asData?.value;
            final originalCompany = ref.read(selectedCompanyProvider);
            final reason = await showDialog<String>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('طلب إرجاع بضاعة'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'اذكر الأصناف والسبب. تراجع الإدارة الطلب وفق السياسة المعتمدة، دون تنفيذ مالي تلقائي.',
                    ),
                    TextField(
                      controller: controller,
                      maxLength: 500,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'الأصناف المطلوب إرجاعها والسبب',
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إلغاء'),
                  ),
                  FilledButton(
                    onPressed: () {
                      if (controller.text.trim().length >= 3) {
                        Navigator.pop(ctx, controller.text);
                      }
                    },
                    child: const Text('إرسال طلب المراجعة'),
                  ),
                ],
              ),
            );
            // The closing animation can still reference the text field.
            await Future<void>.delayed(const Duration(milliseconds: 300));
            controller.dispose();
            if (reason == null || !context.mounted) return;
            var message =
                'تعذر تقديم الطلب. راجع الحساب والشركة والاستلام المثبت.';
            try {
              if (!identical(
                    ref.read(sessionProvider).asData?.value,
                    original,
                  ) ||
                  ref.read(selectedCompanyProvider) != originalCompany) {
                throw StateError('return_context_changed');
              }
              await ref.read(customerReturnSubmitProvider)(id, reason);
              message =
                  'حُفظ طلب الإرجاع للمراجعة، دون تغيير الفاتورة أو صرف مبلغ.';
            } catch (_) {
              /* fail closed, no alternate writes or auto retry */
            }
            if (context.mounted) {
              showAutoSnack(context, message);
            }
          },
        );
      },
    );
  }
}
