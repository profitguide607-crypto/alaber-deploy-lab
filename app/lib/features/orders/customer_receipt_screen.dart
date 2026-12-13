import '../../core/widgets/header_tools.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/routing/app_preferences.dart';
import 'customer_receipt_remote.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/session/session_providers.dart';
import '../accounting/local_sales_accounting.dart';
import '../customers/customer_admin_engine.dart';
import '../cart/commerce_repository.dart';
import 'customer_receipt_service.dart';
import 'customer_receipt_context.dart';
import 'customer_receipt_payment_state.dart';
import 'package:app/core/widgets/status_snack.dart';

class CustomerReceiptScreen extends ConsumerStatefulWidget {
  const CustomerReceiptScreen({required this.orderId, super.key});
  final String orderId;
  @override
  ConsumerState<CustomerReceiptScreen> createState() => _ReceiptState();
}

class _ReceiptState extends ConsumerState<CustomerReceiptScreen> {
  final _undertaking = TextEditingController();
  bool _accepted = false, _busy = false;
  int _generation = 0;
  @override
  void didUpdateWidget(covariant CustomerReceiptScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderId != widget.orderId) {
      _generation++;
      _accepted = false;
      _busy = false;
      _error = null;
      _undertaking.clear();
    }
  }

  String? _error;
  @override
  void dispose() {
    _undertaking.dispose();
    super.dispose();
  }

  Future<void> _confirm(Map<String, dynamic> order) async {
    if (_busy || !_accepted) return;
    final generation = _generation, orderId = widget.orderId;
    final actor = ref.read(sessionProvider).asData?.value;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final db = await ref.read(localDatabaseProvider.future);
      if (!mounted ||
          generation != _generation ||
          orderId != widget.orderId ||
          !identical(actor, ref.read(sessionProvider).asData?.value)) {
        throw StateError('receipt_context_changed');
      }
      final store = LocalEntityStore(db);
      final user = actor;
      if (user == null) throw StateError('permission_denied');
      final company = '${order['company_id']}';
      final rows = db.entityRecords('order').where((r) {
        final item = store.get('order', '${r['entity_id']}');
        return item?['id'] == widget.orderId &&
            item?['company_id'] == company &&
            (item?['owner_account_id'] == user.id ||
                LocalEntityStore.scopeOfId('${r['entity_id']}')
                        ?.startsWith('account=${user.id};') ==
                    true);
      }).toList();
      if (rows.length != 1) throw StateError('order_not_found');
      final scope = LocalEntityStore.scopeOfId('${rows.single['entity_id']}');
      if (scope == null) throw StateError('order_scope_required');
      final companyRow = store.get('company', company);
      if (companyRow?['local_only'] != true && companyRow?['local_only'] != 1) {
        final state = await ref.read(
          customerReceiptPaymentProvider(orderId).future,
        );
        if (!mounted ||
            generation != _generation ||
            !identical(actor, ref.read(sessionProvider).asData?.value) ||
            !state.canConfirm) {
          throw StateError('receipt_payment_not_verified');
        }
        final paid = state.paid;
        final done = await CustomerReceiptRemote(store, ref.read(dioProvider))
            .submit(
              scope: scope,
              order: order,
              mode: paid ? 'paid' : 'credit',
              undertaking: paid ? '' : _undertaking.text,
              networkAllowed: ref.read(networkSettingsProvider).allowsNetwork,
            );
        ref.invalidate(orderDetailProvider(orderId));
        ref.invalidate(customerReceiptPaymentProvider(orderId));
        ref.invalidate(ordersProvider);
        if (mounted &&
            generation == _generation &&
            identical(actor, ref.read(sessionProvider).asData?.value)) {
          showAutoSnack(context, done
                    ? 'تم تأكيد الاستلام'
                    : 'حُفظ تأكيد الاستلام محلياً وينتظر تأكيد السيرفر',);
          Navigator.of(context).pop();
        }
        return;
      }
      final invoice = LocalSalesAccounting(store)
          .invoice(company, widget.orderId);
      final customer = store.get('customer', '${order['customer_id']}');
      final state = invoice == null
          ? const CustomerReceiptPaymentState(
              balance: null,
              creditApproved: false,
            )
          : CustomerReceiptPaymentState.fromSnapshot(
              invoice,
              creditApproved:
                  customer?['company_id'] == company &&
                  CustomerReceiptPaymentState.approvedCredit(customer),
            );
      if (!state.canConfirm) throw StateError('receipt_payment_not_verified');
      final balance = state.balance;
      CustomerReceiptService(store).confirm(
        company: company,
        orderId: widget.orderId,
        scope: scope,
        actor: user,
        mode: balance == 0 ? 'paid' : 'credit',
        undertaking: balance == 0 ? '' : _undertaking.text,
      );
      ref.invalidate(orderDetailProvider(widget.orderId));
      ref.invalidate(ordersProvider);
      // T10: بعد تحصيل مبلغ الطلب، اعرض إضافة العميل تلقائياً إلى «العملاء
      // والزوار» إذا لم يكن الطلب مربوطاً بعميل مسجل — نفس محرك العملاء
      // ونفس مسار زر (+) في شاشة العملاء، بلا قاعدة بيانات إضافية.
      final customerId = '${order['customer_id'] ?? ''}';
      final knownCustomer =
          customerId.isNotEmpty && store.get('customer', customerId) != null;
      if (mounted && !knownCustomer) {
        final name = TextEditingController(
          text: '${order['customer_name'] ?? ''}',
        );
        final phone = TextEditingController();
        var tier = 'cash';
        final offered = await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          builder: (sheetContext) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 16,
              left: 16,
              right: 16,
              top: 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'تم تأكيد الاستلام. هل تريد إضافة العميل إلى «العملاء والزوار»؟',
                  style: Theme.of(sheetContext).textTheme.titleSmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'الاسم'),
                ),
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'الهاتف'),
                ),
                const SizedBox(height: 8),
                StatefulBuilder(
                  builder: (context, setSheet) => DropdownButtonFormField<String>(
                    value: tier,
                    decoration: const InputDecoration(labelText: 'التصنيف'),
                    items: const [
                      DropdownMenuItem(value: 'visitor', child: Text('زائر')),
                      DropdownMenuItem(value: 'cash', child: Text('نقدي')),
                      DropdownMenuItem(value: 'merchant', child: Text('تاجر')),
                    ],
                    onChanged: (v) => setSheet(() => tier = v ?? 'cash'),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(sheetContext, false),
                      child: const Text('لاحقاً'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () => Navigator.pop(sheetContext, true),
                      icon: const Icon(Icons.check),
                      label: const Text('إضافة'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
        if (offered == true && name.text.trim().isNotEmpty && mounted) {
          final db = await ref.read(localDatabaseProvider.future);
          CustomerAdminEngine(db).submitRegistration(
            companyId: company,
            name: name.text.trim(),
            phone: phone.text.trim(),
            kind: tier,
          );
          if (mounted) {
            showAutoSnack(context, 'أُضيف العميل كطلب قيد الموافقة في «العملاء والزوار»');
          }
        }
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(
          () => _error = e.toString().contains('server_contract')
              ? 'هذا الطلب السحابي يحتاج عقد استلام السيرفر. لم يُسجل استلام أو قيد.'
              : 'تعذر إتمام الاستلام. تحقق من الشحن وسند الدفع والتعهد ثم أعد المحاولة.',
        );
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: const [HeaderTools()],
      title: const Text('الاستلام النهائي'),
    ),
    body: ref
        .watch(orderDetailProvider(widget.orderId))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Center(child: Text('تعذر قراءة الطلب')),
          data: (order) {
            final payment = ref.watch(
              customerReceiptPaymentProvider(widget.orderId),
            );
            final state = payment.asData?.value;
            final paid = state?.paid == true;
            final credit = state?.requiresUndertaking == true;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(
                      'طلب ${order['order_number'] ?? ''}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      paid
                          ? 'حالة الدفع: مدفوع'
                          : credit
                          ? 'حالة الدفع: آجل معتمد / رصيد مستحق'
                          : 'حالة الدفع: نقدي / التحصيل لم يثبت بعد',
                    ),
                    const Text(
                      'لا يثبت زر الاستلام تحصيلاً نقدياً. حالة الدفع من السندات المعتمدة فقط.',
                    ),
                    if (payment.isLoading) const LinearProgressIndicator(),
                    if (payment.hasError)
                      TextButton(
                        onPressed: () => ref.invalidate(
                          customerReceiptPaymentProvider(widget.orderId),
                        ),
                        child: const Text(
                          'تعذر التحقق من حالة الفاتورة؛ أعد المحاولة',
                        ),
                      ),
                    if (state != null && !state.canConfirm)
                      const Text(
                        'لا يمكن اعتماد الاستلام كبيع آجل لهذا الطلب. يلزم سند تحصيل معتمد أو اعتماد ائتماني صريح للعميل؛ لا يُنشئ زر الاستلام دفعة.',
                      ),
                    if (credit) ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: _undertaking,
                        enabled: !_busy,
                        onChanged: (_) => setState(() {}),
                        maxLength: 500,
                        minLines: 2,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'الاسم والتعهد بسداد الرصيد المتبقي',
                          helperText:
                              'إقرار نصي محفوظ، وليس توقيعاً إلكترونياً موثقاً',
                        ),
                      ),
                      if (order['collector_role'] != null)
                        Text('المحصل المعين: ${order['collector_role']}'),
                      if (order['driver_role'] != null)
                        Text('مندوب التوصيل: ${order['driver_role']}'),
                    ],
                    CheckboxListTile(
                      value: _accepted,
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _accepted = v ?? false),
                      title: const Text('أؤكد أنني استلمت المنتجات فعلياً'),
                    ),
                    if (_error != null)
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    FilledButton.icon(
                      onPressed:
                          !_accepted ||
                              _busy ||
                              state?.canConfirm != true ||
                              (credit && _undertaking.text.trim().length < 3) ||
                              order['status'] != 'shipped'
                          ? null
                          : () => _confirm(order),
                      icon: const Icon(Icons.check),
                      label: Text(_busy ? 'جارٍ الحفظ…' : 'تم الاستلام'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
  );
}
