part of 'local_data_management_screen.dart';

extension _OperationReviewActions on _LocalDataManagementScreenState {
  bool _canReviewOperations(LocalDatabase db) {
    return ref.read(localOperationReviewServiceProvider).allowed(db);
  }

  Future<void> _reviewOperations(LocalDatabase db) async {
    if (!_canReviewOperations(db)) return;
    final actor = ref.read(sessionProvider).asData!.value!;
    final rows = db.inspectUncertainOperations(
      actor: actor.id,
      allOwners: actor.isWorkspaceOwner,
      company: ref.read(selectedCompanyProvider),
    );
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('مراجعة العمليات غير المؤكدة'),
        content: SizedBox(
          width: 680,
          height: 440,
          child: rows.isEmpty
              ? const Center(
                  child: Text(
                    'لا عمليات غير مؤكدة ضمن النطاق المصرح. هذا لا يعتمد إعادة الربط.',
                  ),
                )
              : ListView(
                  children: [
                    const Text(
                      'لا تُحذف العمليات ولا تتغير مفاتيحها. التعارض والقديم يتطلبان مصالحة بأدلة؛ إعادة المحاولة متاحة فقط للأمر القياسي لنفس المالك وبعد فشل عابر أو انتهاء حجز إرسال.',
                    ),
                    for (final row in rows)
                      ListTile(
                        title: Text('${row['entityType']} · ${row['status']}'),
                        subtitle: Text(
                          '${row['id']}\nمحاولات: ${row['attempts']} · ${row['protocol'] ?? 'قديم — مراجعة يدوية'}',
                        ),
                        onTap: () => _inspectReceipt(db, row),
                        trailing: IconButton(
                          tooltip: 'تسجيل مراجعة / تعافٍ',
                          icon: const Icon(Icons.fact_check_outlined),
                          onPressed: () async {
                            Navigator.pop(dialog);
                            await _reviewOperation(db, row);
                          },
                        ),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('إغلاق دون تغيير الربط'),
          ),
        ],
      ),
    );
  }

  Future<void> _reviewOperation(
    LocalDatabase db,
    Map<String, Object?> row,
  ) async {
    final note = TextEditingController();
    bool retry = false;
    final user = ref.read(sessionProvider).asData!.value!;
    final company = ref.read(selectedCompanyProvider);
    final settings = ref.read(networkSettingsProvider);
    final retryAllowed =
        row['canRetry'] == true &&
        !user.isLocalOnly &&
        !db.requiresRestoreReview &&
        settings.allowsNetwork &&
        settings.syncEnabled;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('توثيق قرار المراجعة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'المفتاح: ${row['id']}\nبصمة الطلب: ${row['hash']}\nلا تُدخل كلمات مرور أو رموز ربط في سجل المراجعة.',
                ),
                TextField(
                  controller: note,
                  maxLength: 1000,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'سبب المراجعة والدليل المتاح',
                    hintText:
                        'دوّن ما راجعته؛ الملاحظة ليست إثبات دفع أو إقرار خادم',
                  ),
                ),
                if (retryAllowed)
                  CheckboxListTile(
                    value: retry,
                    onChanged: (value) =>
                        setDialog(() => retry = value ?? false),
                    title: const Text(
                      'أعد المحاولة بالمفتاح والبيانات نفسيهما فقط',
                    ),
                  ),
                if (!retryAllowed)
                  const Text(
                    'إعادة الإرسال غير متاحة. القديم والتعارض والحظر يتطلبان أدلة ومصالحة مستقلة؛ لا تجاوز تلقائي.',
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('تسجيل القرار'),
            ),
          ],
        ),
      ),
    );
    final text = note.text;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    note.dispose();
    if (accepted != true || !mounted) return;
    try {
      await ref
          .read(localOperationReviewServiceProvider)
          .decide(
            db,
            row,
            expectedActor: user,
            expectedCompany: company,
            note: text,
            retry: retry,
          );
      if (mounted) await _reviewOperations(db);
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'لم يعتمد القرار. تحقق من الصلاحيات والملاحظة وحالة العملية؛ البيانات الأصلية باقية.',);
      }
    }
  }

  Future<void> _inspectReceipt(
    LocalDatabase db,
    Map<String, Object?> row,
  ) async {
    final actor = ref.read(sessionProvider).asData?.value;
    final company = ref.read(selectedCompanyProvider);
    try {
      final receipt = await ref
          .read(localOperationReviewServiceProvider)
          .receipt(db, row);
      if (!mounted ||
          !identical(ref.read(sessionProvider).asData?.value, actor) ||
          ref.read(selectedCompanyProvider) != company) {
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('دليل السيرفر — للقراءة فقط'),
          content: Text(
            receipt['found'] == true
                ? 'يوجد إيصال دائم لهذا المفتاح ضمن حسابك.\nبصمة السيرفر: ${receipt['serverRequestHash']}\nوجود الإيصال لا يثبت مطابقة البيانات المحلية. لا يعتمد هذا العرض التسوية أو الدفع ولا يرفع حظر الاستعادة.'
                : 'لم يظهر إيصال لهذا المفتاح في الوجهة الحالية. الغياب ليس دليلاً على عدم التنفيذ، ولا يجيز مفتاحاً جديداً أو مسح العملية.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('إغلاق دون تغيير الحالة'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذر فحص الإيصال. قد يكون الاتصال محظوراً أو الحساب محلياً؛ العملية الأصلية باقية.',);
      }
    }
  }
}
