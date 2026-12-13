part of 'manual_sales_screen.dart';

// الأفعال امتداد على حالة الشاشة نفسها؛ setState هنا داخل نطاقها.
// ignore_for_file: invalid_use_of_protected_member

/// أفعال شاشة فاتورة المبيعات اليدوية: محرر البنود، الترحيل المحلي أولاً،
/// الإرسال مسار ثانٍ لا يعترض الحفظ، ومزامنة القراءة عند الطلب فقط.
extension _ManualSalesActions on _ManualSalesScreenState {
  Widget _lineEditor(
    String companyId,
    int index,
    List<Map<String, dynamic>> variants,
  ) {
    final line = _lines[index];
    return Card(
      key: ValueKey('manual-sales-line-$index'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'بند ${index + 1}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (_lines.length > 1)
                  IconButton(
                    tooltip: 'حذف البند',
                    onPressed: _saving
                        ? null
                        : () =>
                              setState(() => _lines.removeAt(index).dispose()),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            DropdownButtonFormField<String>(
              key: ValueKey((companyId, line.variantId)),
              initialValue:
                  variants.any((row) => row['variant_id'] == line.variantId)
                  ? line.variantId
                  : null,
              decoration: const InputDecoration(labelText: 'الصنف'),
              items: variants
                  .map(
                    (variant) => DropdownMenuItem(
                      value: variant['variant_id']?.toString(),
                      child: Text(
                        '${variant['variant_sku']} — ${variant['product_name_ar'] ?? variant['variant_name']}',
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() {
                line.variantId = value;
                for (final variant in variants) {
                  if (variant['variant_id']?.toString() == value) {
                    final price = variant['unit_price_minor'];
                    line.unitPrice.text = price is int ? '$price' : '0';
                    break;
                  }
                }
              }),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: line.quantity,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'الكمية'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: line.unitPrice,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'سعر الوحدة',
                      hintText: 'مثال: 100',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // R173: الخصم والضريبة لكل بند — نفس حقول فاتورة المشتريات
            // («خصم %» و«ضريبة %» بنطاق 0–100 ونقطة أساس داخلياً).
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: line.discountBp,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'خصم %',
                      hintText: 'مثال: 5',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: line.taxBp,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'ضريبة %',
                      hintText: 'مثال: 15',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// المسار الأساسي: حفظ وترحيل محلي فوري (قيد + مخزون + دفتر عميل)
  /// دون أي اعتماد على الشبكة. الإرسال يبقى ممكناً لاحقاً من نفس السجل.
  Future<void> _postLocally({
    required String paymentMethod,
    required bool canUseCash,
    required bool canUseCredit,
    required Map<String, String> customerNames,
    required Set<Object?> warehouseIds,
    required Set<Object?> variantIds,
  }) async {
    if (_saving) return;
    final companyId = _companyId;
    final warehouseId = _warehouseId;
    final customerId = _customerId;
    final currency = _currency;
    if (companyId == null ||
        warehouseId == null ||
        customerId == null ||
        currency == null) {
      _message('اختر الشركة والمخزن والعميل والعملة أولاً.');
      return;
    }
    if (paymentMethod == 'credit' && !canUseCredit) {
      _message('الآجل يحتاج عميلاً ذا حساب ائتماني معتمد.');
      return;
    }
    if (paymentMethod == 'cash' && !canUseCash) {
      _message('النقدي يتطلب صلاحية تسجيل المقبوضات لهذه الشركة.');
      return;
    }
    final lines = <SalesLineInput>[];
    final variants = <String>{};
    for (final draft in _lines) {
      final variantId = draft.variantId;
      final quantity = int.tryParse(draft.quantity.text.trim());
      final unitPriceMinor = int.tryParse(draft.unitPrice.text.trim());
      // R173: الخصم والضريبة نسب مئوية (0–100) كما في فاتورة المشتريات؛
      // الفارغ = صفر، والقيم العشرية تُقرأ كنسبة مئوية ونحوّلها لنقطة أساس.
      final discountPercent =
          double.tryParse(draft.discountBp.text.trim().replaceAll(',', '.')) ??
          0;
      final taxPercent =
          double.tryParse(draft.taxBp.text.trim().replaceAll(',', '.')) ?? 0;
      final discountBp = (discountPercent * 100).round();
      final taxBp = (taxPercent * 100).round();
      if (variantId == null ||
          !variantIds.contains(variantId) ||
          quantity == null ||
          quantity < 1 ||
          unitPriceMinor == null ||
          unitPriceMinor < 0 ||
          discountBp < 0 ||
          discountBp > 10000 ||
          taxBp < 0 ||
          taxBp > 10000) {
        _message('أكمل الصنف والكمية والسعر لكل بند (النسب 0–100).');
        return;
      }
      if (!variants.add(variantId)) {
        _message('اجمع كمية الصنف نفسه في بند واحد.');
        return;
      }
      lines.add(
        SalesLineInput(
          productId: variantId,
          quantity: quantity,
          unitCost: unitPriceMinor,
          discountBp: discountBp,
          taxBp: taxBp,
        ),
      );
    }
    if (lines.every((line) => line.unitCost == 0)) {
      _message('الفاتورة المجانية غير مدعومة.');
      return;
    }
    final db = ref.read(localDatabaseProvider).asData?.value;
    final actor = ref.read(sessionProvider).asData?.value?.id;
    if (db == null || db.isClosed || actor == null || actor.isEmpty) {
      _message('يلزم مستخدم نشط لترحيل الفاتورة.');
      return;
    }
    setState(() => _saving = true);
    try {
      final engine = SalesPostingEngine(LocalEntityStore(db));
      final invoiceId = _draftInvoiceNumber ??= newManualSalesNumber(
        LocalEntityStore(db)
            .list(SalesPostingEngine.invoiceType)
            .where(
              (row) =>
                  row['company_id'] == companyId && row['status'] == 'posted',
            )
            .toList(),
      );
      final posted = engine.postInvoice(
        invoiceId: invoiceId,
        actor: actor,
        companyId: companyId,
        customerId: customerId,
        customerName: customerNames[customerId],
        warehouseId: warehouseId,
        currency: currency,
        lines: lines,
        at: _invoiceDate,
        rateMicro: 1000000,
        cash: paymentMethod == 'cash',
      );
      final balance = engine.customerBalance(companyId, customerId);
      if (mounted) {
        setState(() {
          _clearCompanyDraft();
          if (_companyId == companyId) _draftInvoiceNumber = null;
        });
        ref.invalidate(manualSalesReportProvider);
        // R173: تفصيل الفاتورة بعد الترحيل بنفس فلسفة «مراجعة قبل الترحيل»
        // في فاتورة المشتريات — الصافي والخصم والضريبة والإجمالي.
        _message(
          'رُحّلت $invoiceId ✓ '
          'الصافي: ${posted.subtotal} · ضريبة: ${posted.tax} · '
          'الإجمالي: ${posted.total} ${posted.currency}'
          '${paymentMethod == 'credit' ? ' · رصيد العميل: $balance' : ''}',
        );
      }
    } on StateError catch (error) {
      if (mounted) _message(_text(error.message));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _text(String code) => switch (code) {
    'sales_local_company_required' => 'سجّل الشركة محلياً قبل الترحيل.',
    'sales_account_requires_configuration' => 'أكمل دليل الحسابات للشركة.',
    'sales_currency_precision_required' => 'دقة العملة غير مهيأة.',
    'sales_product_scope_invalid' => 'صنف خارج نطاق الشركة أو المخزن.',
    'sales_return_exceeds_invoiced' => 'الكمية تفوق المتبقي للإرجاع.',
    'sales_invoice_not_found' => 'لا توجد فاتورة مرحّلة بهذا الرقم.',
    _ => 'تعذر الترحيل: $code',
  };

  Future<void> _retry(String companyId, String operationId) async {
    setState(() => _syncing = true);
    try {
      await ref.read(manualSalesRepositoryProvider).retryPending(operationId);
      await ref.read(syncRuntimeProvider).runNow();
    } catch (_) {
      if (mounted) {
        _message('تعذرت إعادة المحاولة الآن؛ سيبقى الطلب المحلي محفوظاً.');
      }
    } finally {
      if (mounted) {
        ref.invalidate(manualSalesReportProvider);
        ref.invalidate(manualSalesPendingProvider(companyId));
        setState(() => _syncing = false);
      }
    }
  }

  Future<void> _refresh(String companyId) async {
    setState(() => _syncing = true);
    try {
      await ref.read(syncRuntimeProvider).runNow();
    } catch (_) {
      if (mounted) {
        _message('تعذر الاتصال بالسيرفر؛ بقيت البيانات المحلية محفوظة.');
      }
    } finally {
      if (mounted) {
        ref.invalidate(manualSalesReportProvider);
        ref.invalidate(manualSalesPendingProvider(companyId));
        setState(() => _syncing = false);
      }
    }
  }

  /// نافذة المردود الواضحة: بحث برقم أي فاتورة مرحّلة (قديمة أو حديثة)،
  /// كميات جزئية محكومة بالمتبقي، وترحيل قيد عكسي متوازن — نفس المكوّن
  /// الموجود أسفل الشاشة بلا أي منطق مكرر.
  void _openReturnDialog() {
    final db = ref.read(localDatabaseProvider).asData?.value;
    if (db == null || db.isClosed) {
      _message('افتح السجل المحلي أولاً.');
      return;
    }
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            child: ManualSalesReturnSection(
              companyId: _companyId ?? '',
              store: LocalEntityStore(db),
            ),
          ),
        ),
      ),
    );
  }

  void _message(String message) {
    // R172: رسائل الحفظ هنا اعتراضات/أخطاء عمداً (اختر…، أكمل…، يتطلب…)
    // أو نجاح ترحيل (رُحّلت) — الفشل أحمر صريحاً، والنجاح أخضر عبر
    // التصنيف التلقائي؛ لا رسالة سوداء في شاشة المبيعات.
    final status = message.contains('رُحّلت') || message.contains('✓')
        ? SnackStatus.success
        : SnackStatus.error;
    showStatusSnack(context, message, status: status);
    return;
  }
}

extension _ManualSalesTotals on _ManualSalesScreenState {
  /// R173: معاينة الإجماليات قبل الترحيل — نفس حسابات المحرك بالضبط
  /// (gross = كمية × سعر، الخصم نسبة منه، الضريبة على الصافي).
  Map<String, int>? _salesTotalsPreview() {
    var gross = 0, discount = 0, tax = 0, total = 0, any = false;
    for (final draft in _lines) {
      final quantity = int.tryParse(draft.quantity.text.trim()) ?? 0;
      final unitPriceMinor = int.tryParse(draft.unitPrice.text.trim()) ?? 0;
      final discountPercent =
          double.tryParse(draft.discountBp.text.trim().replaceAll(',', '.')) ??
          0;
      final taxPercent =
          double.tryParse(draft.taxBp.text.trim().replaceAll(',', '.')) ?? 0;
      if (quantity <= 0 && unitPriceMinor <= 0) continue;
      any = true;
      final line = SalesLineInput(
        productId: draft.variantId ?? '-',
        quantity: quantity < 1 ? 1 : quantity,
        unitCost: unitPriceMinor,
        discountBp: (discountPercent * 100).round().clamp(0, 10000),
        taxBp: (taxPercent * 100).round().clamp(0, 10000),
      );
      gross += line.gross;
      discount += line.discount;
      tax += line.tax;
      total += line.total;
    }
    if (!any) return null;
    return {'gross': gross, 'discount': discount, 'tax': tax, 'total': total};
  }
}
