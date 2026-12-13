part of 'sales_aftercare_panel.dart';

// ignore_for_file: invalid_use_of_protected_member
/// Round 82 / LEGACY-R23-03: the refund request status shown to the user.
/// The server derives this value from the refund EVENT stream
/// (customer_refund_events, 065:30-37; projection customer-return-projection.ts:25-30),
/// so `uncertain` is a real state of the lifecycle and must not be folded into `reserved`.
/// Display only — no capture, authority or posting logic is touched here.
String refundStateLabel(Object? state) => switch (state) {
  'posted' => 'صرف نُفذ فعلاً بدليل مستقل',
  'not_sent' => 'قرار موثق بعدم الإرسال وتحرير الحجز',
  'uncertain' => 'التحويل غير مؤكد — الحجز قائم',
  'reserved' => 'محجوز بانتظار قرار الصرف',
  _ => 'حالة غير معروفة',
};

extension _AftercareSettlementUI on _SalesAftercarePanelState {
  Widget _settlement(String company) {
    final access = ref.read(aftercareSettlementRepositoryProvider);
    if (!access.allowed(company, ['orders:write', 'accounting:read'])) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(14),
          child: Text(
            'عرض تسوية الرصيد يتطلب صلاحيات إدارة الطلبات وقراءة المحاسبة للشركة. يحددها مسؤول المستخدمين.',
          ),
        ),
      );
    }
    final provider = aftercareSummaryProvider((
      company: company,
      order: widget.orderId,
    ));
    final state = ref.watch(provider),
        repo = ref.read(aftercareSettlementRepositoryProvider);
    final actor = ref.watch(sessionProvider).asData?.value;
    final pending = repo.pending(company, widget.orderId);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'فشل التوصيل وتسوية رصيد العميل',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text(
              'لا ينفذ التطبيق تحويلاً بنكياً أو محفظياً. الحجز لا يصرف مالاً. ترحيل الصرف اليدوي يتطلب دليلاً ومراجعاً مخولاً آخر؛ عند الشك يظل المبلغ محجوزاً.',
            ),
            for (final intent in pending)
              ListTile(
                title: const Text('طلب غير مؤكد — لا تنشئ بديلاً'),
                subtitle: Text('${intent['action']} · ${intent['id']}'),
                trailing: TextButton(
                  onPressed: _busy
                      ? null
                      : () => _settlementWork(
                          () => repo.retry(
                            company,
                            widget.orderId,
                            '${intent['id']}',
                          ),
                        ),
                  child: const Text('إعادة نفس المفتاح'),
                ),
              ),
            for (final intent in pending.where((r) => r['local'] == false))
              TextButton.icon(
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('قراءة قرار السيرفر الموثق دون إعادة الإرسال'),
                onPressed: _busy
                    ? null
                    : () => _settlementWork(
                        () => repo.reviewDecision(
                          company,
                          widget.orderId,
                          '${intent['id']}',
                        ),
                      ),
              ),
            if (repo.decisionHistory(company, widget.orderId).isNotEmpty)
              ExpansionTile(
                title: const Text('أدلة القرارات النهائية المحفوظة'),
                children: [
                  for (final row in repo.decisionHistory(
                    company,
                    widget.orderId,
                  ))
                    ListTile(
                      title: Text(
                        row['status'] == 'rejected'
                            ? 'رفض موثق دون أثر — أعد المراجعة قبل طلب جديد'
                            : 'تنفيذ مثبت بإيصال السيرفر',
                      ),
                      subtitle: Text('${row['id']} · ${row['action']}'),
                    ),
                ],
              ),
            if (_message.isNotEmpty) Text(_message),
            state.when(
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => TextButton(
                onPressed: () => ref.invalidate(provider),
                child: const Text(
                  'تعذر تحميل رصيد النطاق المصرح — تحديث دون بيانات بديلة',
                ),
              ),
              data: (summary) {
                final balance = summary['balance'] as Map,
                    requests = (summary['requests'] as List).cast<Map>();
                final currency = '${summary['currency']}';
                final currentCompany = ref
                    .read(localDatabaseProvider)
                    .asData
                    ?.value;
                final store = currentCompany == null
                    ? null
                    : LocalEntityStore(currentCompany);
                final isLocal = store != null && repo.local(store, company);
                bool can(String permission) =>
                    actor?.hasPermissionFor(company, permission) == true;
                final canFail =
                    can('orders:write') &&
                    can('inventory:write') &&
                    can('accounting:write');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'العملة: $currency · متاح للحجز: ${balance['available_minor']} · محجوز: ${balance['reserved_minor']} · صرف مرحل: ${balance['refunded_minor']} (وحدات صغرى)',
                    ),
                    if (summary['awaitingReceipt'] == true &&
                        summary['orderStatus'] == 'shipped' &&
                        canFail) ...[
                      if (isLocal &&
                          (summary['shipment'] as Map?)?['status'] !=
                              'delivery_failed')
                        OutlinedButton(
                          onPressed: _busy || pending.isNotEmpty
                              ? null
                              : () => _settlementDialog(
                                  company,
                                  summary,
                                  'mark-failed',
                                ),
                          child: const Text(
                            'تسجيل تعذر التسليم دون اعتراف بالبيع',
                          ),
                        ),
                      if ((summary['shipment'] as Map?)?['status'] ==
                          'delivery_failed')
                        FilledButton.tonal(
                          onPressed: _busy || pending.isNotEmpty
                              ? null
                              : () => _settlementDialog(
                                  company,
                                  summary,
                                  'failed-delivery',
                                ),
                          child: const Text(
                            'إغلاق بعد استلام المستودع الفعلي وإتاحة الدفعة كرصيد عميل',
                          ),
                        ),
                    ],
                    if (can('payments:write') &&
                        (balance['available_minor'] as num) > 0)
                      OutlinedButton(
                        onPressed: _busy || pending.isNotEmpty
                            ? null
                            : () => _settlementDialog(
                                company,
                                summary,
                                'refunds',
                              ),
                        child: const Text(
                          'حجز طلب صرف من الرصيد المتاح — دون تحويل',
                        ),
                      ),
                    for (final request in requests)
                      ListTile(
                        title: Text(
                          '${request['amount_minor']} ${request['currency']} · ${refundStateLabel(request['status'])}',
                        ),
                        subtitle: Text('طلب ${request['id']}'),
                        trailing:
                            ![
                              'reserved',
                              'uncertain',
                            ].contains(request['status'])
                            ? null
                            : PopupMenuButton<String>(
                                enabled:
                                    !_busy &&
                                    pending.isEmpty &&
                                    can('payments:write'),
                                onSelected: (kind) => _settlementDialog(
                                  company,
                                  summary,
                                  'refunds/${request['id']}/events',
                                  kind: kind,
                                  request: request,
                                ),
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'uncertain',
                                    child: Text(
                                      'التحويل غير مؤكد — إبقاء الحجز',
                                    ),
                                  ),
                                  if (request['actor_id'] != actor?.id)
                                    const PopupMenuItem(
                                      value: 'posted',
                                      child: Text(
                                        'تسجيل صرف نُفذ فعلاً بدليل مستقل',
                                      ),
                                    ),
                                  if (request['actor_id'] != actor?.id &&
                                      can('companies:manage'))
                                    const PopupMenuItem(
                                      value: 'not_sent',
                                      child: Text(
                                        'قرار موثق بعدم الإرسال وتحرير الحجز',
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    for (final event in (summary['events'] as List).cast<Map>())
                      Text(
                        '${event['kind']} · ${event['note']} · ${event['created_at']}',
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _settlementWork(Future<Object?> Function() action) async {
    if (_busy) return;
    final actor = ref.read(sessionProvider).asData?.value,
        db = ref.read(localDatabaseProvider).asData?.value;
    final company = ref.read(selectedCompanyProvider);
    final order = widget.orderId;
    setState(() {
      _busy = true;
      _message = '';
    });
    try {
      final result = await action();
      if (mounted &&
          identical(actor, ref.read(sessionProvider).asData?.value) &&
          identical(db, ref.read(localDatabaseProvider).asData?.value) &&
          company == ref.read(selectedCompanyProvider) &&
          order == widget.orderId) {
        setState(
          () => _message = result == 'rejected'
              ? 'ثبت رفض الطلب دون أثر مع حفظ أصله ودليله؛ راجع الحالة الحالية قبل إنشاء طلب جديد.'
              : result == 'applied'
              ? 'ثبت تنفيذ الطلب بإيصال السيرفر وحُفظ الدليل دون إعادة إرساله.'
              : 'سُجّل القرار؛ الحجز أو القيد ليس إشعاراً من مزود تحويل خارجي.',
        );
      }
    } catch (_) {
      if (mounted &&
          identical(actor, ref.read(sessionProvider).asData?.value) &&
          identical(db, ref.read(localDatabaseProvider).asData?.value) &&
          company == ref.read(selectedCompanyProvider) &&
          order == widget.orderId) {
        setState(
          () => _message = 'لم يُؤكد القرار. إن وُجد طلب معلق فأعده بنفس المفتاح؛ التعارض أو الرفض الدائم يحتاج مراجعة دون حذف الأدلة.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _settlementDialog(
    String company,
    Map<String, dynamic> summary,
    String action, {
    String? kind,
    Map? request,
  }) async {
    final actor = ref.read(sessionProvider).asData?.value,
        db = ref.read(localDatabaseProvider).asData?.value;
    final order = widget.orderId;
    final note = TextEditingController(),
        amount = TextEditingController(),
        evidence = TextEditingController();
    final assets = (summary['assetAccounts'] as List).cast<Map>();
    String? asset;
    bool physical = false, executed = false;
    final form = GlobalKey<FormState>();
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => StatefulBuilder(
        builder: (context, inner) => AlertDialog(
          title: Text(
            action == 'refunds'
                ? 'حجز مبلغ — لا صرف'
                : action == 'failed-delivery'
                ? 'تأكيد استلام المرتجع وإغلاق التسليم'
                : kind == 'posted'
                ? 'تسجيل صرف يدوي موثق'
                : 'قرار متابعة موثق',
          ),
          content: SizedBox(
            width: 520,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'الطلب: $order · العملة: ${summary['currency']} · الدفعات المسجلة: ${summary['paidMinor']} وحدة صغرى',
                    ),
                    TextFormField(
                      controller: note,
                      maxLength: 1000,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText:
                            'السبب والدليل — لا تدخل أسراراً أو بيانات دخول',
                      ),
                      validator: (v) => (v ?? '').trim().length < 10
                          ? 'عشرة أحرف على الأقل'
                          : null,
                    ),
                    if (action == 'refunds') ...[
                      TextFormField(
                        controller: amount,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'المبلغ بوحدات العملة الصغرى — لا تبديل عملة أو تحويل تلقائي',
                        ),
                        validator: (v) {
                          final n = int.tryParse(v ?? '');
                          return n == null ||
                                  n <= 0 ||
                                  n >
                                      (summary['balance']
                                          as Map)['available_minor']
                              ? 'مبلغ ضمن الرصيد المتاح مطلوب'
                              : null;
                        },
                      ),
                      DropdownButtonFormField<String>(
                        initialValue: asset,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'حساب نقد/بنك/محفظة فعلي بنفس العملة',
                        ),
                        items: [
                          for (final a in assets)
                            DropdownMenuItem(
                              value: '${a['id']}',
                              child: Text(
                                '${a['code']} · ${a['name_ar']}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        validator: (v) => v == null ? 'اختر حساب الصرف' : null,
                        onChanged: (v) => inner(() => asset = v),
                      ),
                    ],
                    if (action == 'failed-delivery')
                      CheckboxListTile(
                        value: physical,
                        onChanged: (v) => inner(() => physical = v ?? false),
                        title: const Text(
                          'استلم المستودع الأصناف فعلياً. لا أستخدم هذا القرار لإثبات تسليم العميل أو رد نقدي.',
                        ),
                      ),
                    if (kind == 'posted') ...[
                      TextFormField(
                        controller: evidence,
                        maxLength: 120,
                        decoration: const InputDecoration(
                          labelText: 'مرجع صرف فعلي مستقل — حروف/أرقام لاتينية',
                        ),
                        validator: (v) =>
                            !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:/-]{5,119}$')
                                .hasMatch((v ?? '').trim())
                            ? 'مرجع موثق مطلوب'
                            : null,
                      ),
                      CheckboxListTile(
                        value: executed,
                        onChanged: (v) => inner(() => executed = v ?? false),
                        title: const Text(
                          'راجعت دليلاً مستقلاً بأن الصرف نُفذ فعلاً. لا أطلب من التطبيق تنفيذ التحويل.',
                        ),
                      ),
                    ],
                    if (kind == 'not_sent')
                      const Text(
                        'هذا إقرار إدارة بعدم إرسال المبلغ استناداً إلى دليل، وليس استنتاجاً من انقطاع الاتصال أو غياب الإيصال.',
                      ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate() &&
                    (action != 'failed-delivery' || physical) &&
                    (kind != 'posted' || executed)) {
                  Navigator.pop(dialog, true);
                }
              },
              child: const Text('اعتماد القرار الموثق'),
            ),
          ],
        ),
      ),
    );
    final body = <String, dynamic>{};
    if (action == 'refunds') {
      body.addAll({
        'amountMinor': int.tryParse(amount.text),
        'assetAccountId': asset,
        'reason': note.text.trim(),
      });
    } else if (action == 'failed-delivery') {
      body.addAll({
        'reason': note.text.trim(),
        'stockReturned': physical,
        'expectedPaidMinor': summary['paidMinor'],
      });
    } else if (action == 'mark-failed') {
      body['reason'] = note.text.trim();
    } else {
      body.addAll({
        'kind': kind,
        'note': note.text.trim(),
        'evidenceReference': evidence.text.trim(),
        'confirmedExecuted': executed,
      });
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
    note.dispose();
    amount.dispose();
    evidence.dispose();
    if (accepted != true ||
        !mounted ||
        !identical(actor, ref.read(sessionProvider).asData?.value) ||
        !identical(db, ref.read(localDatabaseProvider).asData?.value) ||
        company != ref.read(selectedCompanyProvider) ||
        order != widget.orderId) {
      return;
    }
    await _settlementWork(
      () => ref
          .read(aftercareSettlementRepositoryProvider)
          .command(company, order, action, body),
    );
  }
}
