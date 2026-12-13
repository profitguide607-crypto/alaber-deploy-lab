part of 'delivery_categories_screen.dart';

// ignore_for_file: invalid_use_of_protected_member
extension _CloudDeliveryManagement on _DeliveryCategoriesScreenState {
  Widget _cloudBody(String company) {
    final state = ref.watch(
      approvedDeliveryCategoriesProvider((company: company, admin: true)),
    );
    final repo = ref.read(deliveryCategoriesRepositoryProvider);
    final pending = repo.pending(company);
    return Column(
      children: [
        if (pending.isNotEmpty)
          for (final intent in pending)
            ListTile(
              leading: const Icon(Icons.pending_actions),
              title: const Text('تعديل شحن غير مؤكد — لا تنشئ مفتاحاً بديلاً'),
              subtitle: Text(
                '${intent['category_id']} · سيعاد إرسال الطلب نفسه فقط. التعارض يتطلب مراجعة ولا يمسح تلقائياً.',
              ),
              trailing: TextButton(
                onPressed: () async {
                  try {
                    await repo.retry(company, '${intent['id']}');
                    if (mounted) setState(() {});
                  } catch (_) {
                    _shippingError();
                  }
                },
                child: const Text('إعادة التحقق بنفس المفتاح'),
              ),
            ),
        for (final intent in pending)
          TextButton.icon(
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('قراءة قرار السيرفر الموثق دون إعادة الإرسال'),
            onPressed: () =>
                _reviewShippingDecision(company, '${intent['id']}'),
          ),
        if (repo.decisionHistory(company).isNotEmpty)
          ExpansionTile(
            title: const Text('أدلة قرارات الشحن المحفوظة'),
            children: [
              for (final row in repo.decisionHistory(company))
                ListTile(
                  title: Text(
                    row['status'] == 'rejected'
                        ? 'رفض دون أثر — حدّث الفئة وراجعها قبل طلب جديد'
                        : 'تعديل مؤكد بإيصال السيرفر',
                  ),
                  subtitle: Text('${row['id']} · ${row['category_id']}'),
                ),
            ],
          ),
        Expanded(
          child: state.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(
                  approvedDeliveryCategoriesProvider((
                    company: company,
                    admin: true,
                  )),
                ),
                child: const Text(
                  'تعذر تحميل فئات السيرفر؛ إعادة المحاولة دون أسعار محلية بديلة',
                ),
              ),
            ),
            data: (rows) => rows.isEmpty
                ? const Center(
                    child: Text(
                      'أضف فئة واربطها بخدمة كتالوج وحساب إيراد توصيل معتمدين.',
                    ),
                  )
                : ListView(
                    children: [
                      for (final row in rows)
                        ListTile(
                          leading: const Icon(Icons.local_shipping_outlined),
                          title: Text(row.nameAr),
                          subtitle: Text(
                            '${row.formatFee()} · إصدار ${row.revision}${row.active ? '' : ' · مؤرشفة'}',
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            tooltip: 'تعديل الفئة وربط حسابها',
                            onPressed: () => _editCloud(company, row),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Future<void> _reviewShippingDecision(String company, String id) async {
    final actor = ref.read(sessionProvider).asData?.value;
    final db = ref.read(localDatabaseProvider).asData?.value;
    try {
      final result = await ref
          .read(deliveryCategoriesRepositoryProvider)
          .reviewDecision(company, id);
      if (!mounted ||
          !identical(actor, ref.read(sessionProvider).asData?.value) ||
          !identical(db, ref.read(localDatabaseProvider).asData?.value) ||
          ref.read(selectedCompanyProvider) != company) {
        return;
      }
      setState(() {});
      showAutoSnack(context, result == 'rejected'
                ? 'حُفظ رفض السيرفر دون أثر؛ حدّث الفئة وراجع التعديل قبل طلب جديد.'
                : 'ثبت التعديل بإيصال السيرفر دون إعادة الإرسال.',);
    } catch (_) {
      if (!mounted ||
          !identical(actor, ref.read(sessionProvider).asData?.value) ||
          !identical(db, ref.read(localDatabaseProvider).asData?.value) ||
          ref.read(selectedCompanyProvider) != company) {
        return;
      }
      showAutoSnack(context, 'لم يوجد دليل نهائي مطابق؛ الطلب باقٍ دون حذف أو فك للحجز.',);
    }
  }

  void _shippingError() {
    if (mounted) {
      showAutoSnack(context, 'لم يُؤكد تعديل فئة الشحن. تحقق من السياق والصلاحيات؛ إن ظهر طلب معلق فأعده بنفس المفتاح ولا تنشئ بديلاً.',);
    }
  }
}
