part of 'sales_aftercare_panel.dart';

// ignore_for_file: invalid_use_of_protected_member

extension _ReturnInspectionUi on _SalesAftercarePanelState {
  Widget _inspectionControls(Map row) {
    var saleable = false;
    try {
      SalesReturnInspection.requireSaleable(Map<String, dynamic>.from(row));
      saleable = true;
    } on StateError catch (_) {
      // Incomplete or non-saleable inspection is a blocker, not an implicit pass.
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          saleable ? 'الفحص مسجل: جميع الأصناف صالحة للبيع؛ لم تُرحّل بعد.' : 'يلزم فحص موثق. التالف أو المحجوز لا يعاد تلقائيًا للمخزون القابل للبيع.',
        ),
        OutlinedButton.icon(
          key: ValueKey('inspect-${row['id']}'),
          onPressed: _busy ? null : () => _inspectDialog(row),
          icon: const Icon(Icons.fact_check_outlined),
          label: const Text('فحص وتصنيف المرتجع دون ترحيل'),
        ),
        FilledButton.icon(
          key: ValueKey('receive-${row['id']}'),
          onPressed: _busy || !saleable
              ? null
              : () async {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('تأكيد الاستلام الفعلي'),
                      content: Text(
                        'هل استلم المستودع ${row['warehouse_id']} الأصناف المفحوصة فعليًا؟ سيُرحّل القيد وتعود الكمية مرة واحدة.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('تأكيد الاستلام'),
                        ),
                      ],
                    ),
                  );
                  if (yes == true && mounted) {
                    await _run(
                      (s) => s.receiveReturn(
                        '${row['id']}',
                        warehouseId: '${row['warehouse_id']}',
                      ),
                    );
                  }
                },
          icon: const Icon(Icons.warehouse_outlined),
          label: const Text('استلام المستودع وترحيل المرتجع'),
        ),
      ],
    );
  }

  Future<void> _inspectDialog(Map row) async {
    final lines = (row['lines'] as List).whereType<Map>().toList();
    final values = <String, String>{}; // Deliberately no assumed condition.
    final note = TextEditingController();
    final form = GlobalKey<FormState>();
    var accepted = false;
    try {
      accepted =
          await showDialog<bool>(
            context: context,
            builder: (ctx) => StatefulBuilder(
              builder: (ctx, change) => AlertDialog(
                title: const Text('فحص الحالة الفعلية لكل صنف'),
                content: SizedBox(
                  width: 520,
                  child: SingleChildScrollView(
                    child: Form(
                      key: form,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final line in lines)
                            DropdownButtonFormField<String>(
                              key: ValueKey('condition-${line['product_id']}'),
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText:
                                    '${line['product_id']} • الكمية ${line['quantity']}',
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'saleable',
                                  child: Text('صالح للبيع بعد الفحص'),
                                ),
                                DropdownMenuItem(
                                  value: 'damaged',
                                  child: Text('تالف — يتطلب معالجة معتمدة'),
                                ),
                                DropdownMenuItem(
                                  value: 'inspection_hold',
                                  child: Text('محجوز للفحص — غير متاح للبيع'),
                                ),
                              ],
                              validator: (v) =>
                                  v == null ? 'اختر الحالة الفعلية' : null,
                              onChanged: (v) {
                                if (v != null) {
                                  values['${line['product_id']}'] = v;
                                }
                              },
                            ),
                          TextFormField(
                            controller: note,
                            minLines: 2,
                            maxLines: 4,
                            maxLength: 500,
                            decoration: const InputDecoration(
                              labelText: 'ملاحظات الفحص',
                              hintText: 'نتيجة الفحص الفعلي وسبب التصنيف',
                            ),
                            validator: (v) => (v?.trim().length ?? 0) < 5
                                ? 'دوّن خمسة أحرف على الأقل'
                                : null,
                          ),
                          const Text(
                            'حفظ الفحص لا يرحّل قيدًا ولا يحرّك المخزون ولا ينفذ استردادًا.',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء'),
                  ),
                  FilledButton(
                    onPressed: () {
                      if (form.currentState!.validate()) {
                        Navigator.pop(ctx, true);
                      }
                    },
                    child: const Text('حفظ الفحص فقط'),
                  ),
                ],
              ),
            ),
          ) ??
          false;
      if (accepted && mounted) {
        await _run(
          (s) => s.inspectReturn(
            '${row['id']}',
            warehouseId: '${row['warehouse_id']}',
            conditions: values,
            note: note.text,
          ),
        );
      }
    } finally {
      // Wait for the dialog exit animation before disposing its editing state.
      await Future<void>.delayed(const Duration(milliseconds: 250));
      note.dispose();
    }
  }
}
