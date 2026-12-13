part of 'delivery_categories_screen.dart';

// ignore_for_file: invalid_use_of_protected_member
extension _CloudDeliveryEditor on _DeliveryCategoriesScreenState {
  Future<void> _editCloud(String company, DeliveryCategory? category) async {
    final actor = ref.read(sessionProvider).asData?.value;
    final database = ref.read(localDatabaseProvider).asData?.value;
    final repo = ref.read(deliveryCategoriesRepositoryProvider);
    Map<String, dynamic> options;
    try {
      options = await repo.options(company);
    } catch (_) {
      _shippingError();
      return;
    }
    if (!mounted ||
        !identical(actor, ref.read(sessionProvider).asData?.value) ||
        !identical(database, ref.read(localDatabaseProvider).asData?.value) ||
        ref.read(selectedCompanyProvider) != company) {
      return;
    }
    final variants = (options['variants'] as List).cast<Map>();
    final accounts = (options['accounts'] as List).cast<Map>();
    final currencies = (options['currencies'] as List).cast<Map>();
    if (variants.isEmpty || accounts.isEmpty || currencies.isEmpty) {
      showAutoSnack(context, 'جهّز خدمة فعلية في الكتالوج وحساب إيراد تحليلياً وعملة فعالة أولاً؛ لن ينشئ التطبيق منتجاً أو حساباً وهمياً.',);
      return;
    }
    final name = TextEditingController(text: category?.nameAr ?? '');
    String? currency = category?.currency,
        service = category?.serviceVariantId,
        account = category?.revenueAccountId;
    bool active = category?.active ?? true;
    int digits(String? code) =>
        (currencies.where((c) => c['code'] == code).firstOrNull?['minor_unit']
                as num?)
            ?.toInt() ??
        0;
    final fee = TextEditingController(
      text: category == null
          ? ''
          : FinancialNumbers.formatMinor(category.feeMinor, digits(currency)),
    );
    final form = GlobalKey<FormState>();
    bool busy = false, uncertain = false;
    String? message;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => StatefulBuilder(
        builder: (context, inner) => PopScope<Object?>(
          canPop: !busy,
          child: AlertDialog(
            title: const Text('فئة التوصيل — مصدر السيرفر'),
            content: AbsorbPointer(
              absorbing: busy || uncertain,
              child: SizedBox(
                width: 480,
                child: Form(
                  key: form,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (message != null)
                          Semantics(liveRegion: true, child: Text(message!)),
                        if (busy) const LinearProgressIndicator(),
                        TextFormField(
                          controller: name,
                          maxLength: 120,
                          decoration: const InputDecoration(
                            labelText: 'اسم الفئة',
                          ),
                          validator: (v) =>
                              (v ?? '').trim().isEmpty ? 'مطلوب' : null,
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: currency,
                          decoration: const InputDecoration(
                            labelText: 'عملة الفئة',
                          ),
                          items: [
                            for (final c in currencies)
                              DropdownMenuItem(
                                value: '${c['code']}',
                                child: Text('${c['code']}'),
                              ),
                          ],
                          validator: (v) => v == null ? 'اختر العملة' : null,
                          onChanged: (v) => inner(() {
                            currency = v;
                            fee.clear();
                          }),
                        ),
                        TextFormField(
                          controller: fee,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FinancialInputFormatter(decimals: digits(currency)),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'مبلغ التوصيل بالعملة المختارة',
                          ),
                          validator: (v) {
                            try {
                              final value = FinancialNumbers.parseMinor(
                                v ?? '',
                                digits(currency),
                              );
                              return value < 0 ? 'مبلغ غير سالب مطلوب' : null;
                            } catch (_) {
                              return 'مبلغ صحيح مطلوب';
                            }
                          },
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: variants.any((v) => v['id'] == service)
                              ? service
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'خدمة توصيل موجودة في الكتالوج',
                          ),
                          items: [
                            for (final v in variants)
                              DropdownMenuItem(
                                value: '${v['id']}',
                                child: Text(
                                  '${v['sku']} · ${v['name']}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          validator: (v) =>
                              v == null ? 'اختر خدمة فعلية' : null,
                          onChanged: (v) => inner(() => service = v),
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: accounts.any((v) => v['id'] == account)
                              ? account
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'حساب إيراد التوصيل التحليلي',
                          ),
                          items: [
                            for (final a in accounts)
                              DropdownMenuItem(
                                value: '${a['id']}',
                                child: Text(
                                  '${a['code']} · ${a['name_ar']}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          validator: (v) =>
                              v == null ? 'اختر حساب الشركة' : null,
                          onChanged: (v) => inner(() => account = v),
                        ),
                        SwitchListTile(
                          value: active,
                          title: const Text('الفئة مفعلة'),
                          onChanged: (v) => inner(() => active = v),
                        ),
                        const Text(
                          'الضريبة تحسبها سياسة الشركة. السعر الجديد لا يغير الطلبات والفواتير المعتمدة.',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(dialog, false),
                child: Text(
                  uncertain ? 'العودة لمراجعة الطلب بنفس المفتاح' : 'إلغاء',
                ),
              ),
              FilledButton(
                onPressed: busy || uncertain
                    ? null
                    : () async {
                        if (!form.currentState!.validate()) return;
                        if (!mounted ||
                            !identical(
                              actor,
                              ref.read(sessionProvider).asData?.value,
                            ) ||
                            !identical(
                              database,
                              ref.read(localDatabaseProvider).asData?.value,
                            ) ||
                            ref.read(selectedCompanyProvider) != company) {
                          inner(
                            () => message = 'تغير سياق الشركة أو الجلسة؛ أغلق النافذة وراجع السياق.',
                          );
                          return;
                        }
                        inner(() {
                          busy = true;
                          message = null;
                        });
                        try {
                          await repo.save(
                            company,
                            id: category?.id,
                            input: {
                              'nameAr': name.text.trim(),
                              'feeMinor': FinancialNumbers.parseMinor(
                                fee.text,
                                digits(currency),
                              ),
                              'currency': currency,
                              'serviceVariantId': service,
                              'revenueAccountId': account,
                              'active': active,
                              'expectedRevision': category?.revision ?? 0,
                            },
                          );
                          if (!dialog.mounted) return;
                          // save() returns only after validating the original command
                          // acknowledgement. Never infer success from a timeout or tap.
                          Navigator.pop(dialog, true);
                        } catch (_) {
                          if (!dialog.mounted) return;
                          inner(() {
                            busy = false;
                            // Even an exception after a server acknowledgement does not
                            // license a fresh key on the stale expectedRevision.
                            uncertain = true;
                            message = 'لم يثبت اكتمال الحفظ في هذه النافذة. احتُفظ بالمدخلات. عد إلى الإدارة واقرأ القرار أو أعد التحقق من الطلب نفسه؛ لا تُنشئ طلبًا بديلًا.';
                          });
                        }
                      },
                child: Text(
                  busy ? 'جارٍ انتظار تأكيد السيرفر…' : 'حفظ بالمراجعة الحالية',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    name.dispose();
    fee.dispose();
    if (!mounted) return;
    setState(() {});
    if (accepted == true &&
        identical(actor, ref.read(sessionProvider).asData?.value) &&
        identical(database, ref.read(localDatabaseProvider).asData?.value) &&
        ref.read(selectedCompanyProvider) == company) {
      showAutoSnack(context, 'تم الحفظ — تأكيد فئة التوصيل من السيرفر');
    }
  }
}
