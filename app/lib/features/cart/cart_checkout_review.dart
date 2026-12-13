part of 'cart_screen.dart';

// ignore_for_file: invalid_use_of_protected_member
extension _CheckoutReview on _CheckoutPanelState {
  Future<void> _submit(DeliveryPolicy policy, DeliveryQuote quote) async {
    if (_busy || !widget.enabled) return;
    if ((_paymentCurrency ?? widget.currency) != widget.currency) {
      await _paymentError(
        'الدفع بعملة مختلفة يتطلب سعر صرف معتمدًا وتسوية محاسبية. اختر عملة الطلب للمتابعة.',
      );
      return;
    }
    final name = _name.text.trim();
    String phone = _phone.text.trim();
    if (!phone.contains('@')) {
      try {
        phone = internationalPhone(phone, _contactCountry);
      } catch (_) {
        await _paymentError('تحقق من البلد ورقم الهاتف');
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _nameError = name.isEmpty ? 'اسم العميل مطلوب.' : null;
      _phoneError = !ContactIdentity.valid(phone)
          ? 'أدخل رقم جوال أو بريداً إلكترونياً صالحاً.'
          : null;
    });
    if ((ref.read(sessionProvider).asData?.value?.isLocalOnly == true ||
            !ref.read(networkSettingsProvider).allowsNetwork) &&
        _addressLine.text.trim().length < 5) {
      await _paymentError('أدخل عنوان تسليم واضحاً (خمسة أحرف على الأقل).');
      return;
    }
    if (_nameError != null || _phoneError != null) {
      await _paymentError(_nameError ?? _phoneError!);
      return;
    }
    if (_method != 'cod' &&
        (_paymentMethodId == null || _reference.text.trim().length < 2)) {
      await _paymentError('اختر البنك أو المحفظة وأدخل رقم العملية الصحيح.');
      return;
    }

    final companyId = widget.items.first['company_id']?.toString() ?? '';
    final warehouseId = widget.items.first['warehouse_id']?.toString() ?? '';
    if (companyId.isEmpty || warehouseId.isEmpty) {
      showAutoSnack(context, 'اختر الشركة والمستودع أولاً.');
      return;
    }
    setState(() => _busy = true);
    try {
      final user = ref.read(sessionProvider).asData?.value;
      final online =
          user?.isLocalOnly != true &&
          ref.read(networkSettingsProvider).allowsNetwork;
      final repository = ref.read(commerceRepositoryProvider);
      final addressState = ref.read(addressesProvider);
      final settledAddress = addressState.isLoading || addressState.hasError
          ? null
          : usableCheckoutAddress(
              addressState.asData?.value ?? const [],
              _addressId,
              online: true,
            );
      if (online && settledAddress == null) {
        showAutoSnack(context, 'اختر عنوان التوصيل.');
        return;
      }
      final reviewedCloudQuote = online
          ? await _reviewCloudQuote(companyId, warehouseId, quote)
          : null;
      if (!mounted) return;
      if (online && reviewedCloudQuote == null) return;
      final localTaxHash = online
          ? null
          : await _reviewLocalTaxQuote(companyId, warehouseId, quote);
      if (!mounted || (!online && localTaxHash == null)) return;
      if (online && _method != 'cod') {
        throw StateError('online_transfer_requires_invoice');
      }
      FocusScope.of(context).unfocus();
      final order = online
          ? await repository.checkout(
              addressId: _addressId!,
              companyId: companyId,
              warehouseId: warehouseId,
              couponCode: _coupon.text.trim().isEmpty
                  ? null
                  : _coupon.text.trim(),
              idempotencyKey: repository.newIdempotencyKey(),
              expectedItems: widget.items,
              reviewedCloudQuote: reviewedCloudQuote,
            )
          : await repository.localCheckout(
              companyId: companyId,
              warehouseId: warehouseId,
              paymentMethod: _method,
              paymentMethodId: _paymentMethodId,
              paymentReference: _reference.text.trim(),
              paymentSenderAccount: _sender.text,
              paymentAttachment: _attachment.text,
              paymentCurrency: _paymentCurrency ?? widget.currency,
              customerName: name,
              phone: phone,
              addressLine: _addressLine.text.trim(),
              serviceArea: _serviceArea,
              deliveryFeeMinor: quote.amountMinor,
              deliveryTierId: quote.tierId,
              deliveryLabel: quote.label,
              deliveryPending: quote.pending,
              reviewedLocalTaxHash: localTaxHash,
            );
      ref.invalidate(cartProvider);
      ref.invalidate(productsProvider);
      ref.invalidate(ordersProvider);
      if (!mounted) return;
      final number = order['order_number']?.toString() ?? '';
      final pending =
          online &&
          (order['local_pending'] == true ||
              order['sync_state'] == 'pending_sync');
      _name.clear();
      _phone.clear();
      _addressLine.clear();
      _reference.clear();
      _sender.clear();
      _attachment.clear();
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.check_circle_outline, size: 44),
          title: Text(
            pending ? 'حُفظ الطلب بانتظار التأكيد' : 'تم إرسال الطلب',
          ),
          content: Text(
            pending
                ? 'الطلب محفوظ محلياً ولم يُؤكد من السيرفر بعد. راجع حالة المزامنة قبل إنشاء طلب آخر.'
                : 'رقم الطلب $number\n'
                      'الإجمالي ${_CheckoutPanelState._money((order['total_minor'] as num?)?.toInt() ?? 0, widget.currency)}\n'
                      'بانتظار موافقة الإدارة على الطلب والتوصيل.',
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('متابعة'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                context.go('/orders');
              },
              child: const Text('طلباتي'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final code = error is StateError ? error.message.toString() : '';
      await _paymentError(switch (code) {
        'commerce_delivery_requires_review' ||
        'checkout_delivery_requires_review' ||
        'checkout_key_requires_review' => 'توجد عملية سلة أو طلب غير مؤكدة. راجع الطلبات والمزامنة قبل إعادة الإرسال؛ لن تُنشأ نسخة أخرى تلقائياً.',
        'cart_revision_refresh_required' ||
        'legacy_local_cart_requires_review' => 'يلزم تحديث السلة من النسخة المتوافقة أو مراجعة العملية القديمة؛ لم تُحذف بياناتك.',
        'server_delivery_quote_required' ||
        'server_delivery_category_required' ||
        'delivery_quote_changed_review_required' ||
        'checkout_quote_changed_review_required' => 'تغير السعر أو الضريبة أو فئة التوصيل. حدّث السلة وراجع العرض الجديد؛ لا ترسل نسخة أخرى من عملية غير مؤكدة.',
        'delivery_category_changed_review_required' => 'تغيرت فئة التوصيل أو عملتها. راجع التسعيرة المعتمدة قبل إعادة الإرسال.',
        'local_tax_quote_changed_review_required' => 'تغيرت السلة أو سياسة الضريبة. راجع الإجمالي الموثق مرة أخرى؛ لم يُنشأ طلب جديد.',
        'tax_functional_currency_required' => 'ضريبة هذا المسار تتطلب عملة الشركة. لم يتم تحويل العملة أو إنشاء الطلب تلقائياً.',
        'sales_tax_rule_requires_review' ||
        'sales_tax_output_account_invalid' =>
          'تحتاج ضريبة المبيعات إلى قاعدة معتمدة وحساب صالح بعملة الشركة.',
        'insufficient_stock' =>
          'تغير المخزون المتاح. عدّل الكمية وحدّث السلة قبل الإرسال.',
        'checkout_product_unavailable' =>
          'لم يعد أحد المنتجات متاحاً للشراء. حدّث السلة.',
        'checkout_product_price_changed' =>
          'تغير سعر أو عملة أحد المنتجات. أعد اختياره وراجع الإجمالي.',
        'delivery_service_area_mismatch' =>
          'اختر منطقة عنوان ضمن مناطق الخدمة المعتمدة للفئة.',
        'payment_sender_account_required' =>
          'أدخل حساب المرسل وفق متطلبات الشركة.',
        'payment_proof_attachment_invalid' =>
          'اختر صورة إشعار صحيحة وفق متطلبات الشركة.',
        'payment_duplicate' => 'رقم العملية مستخدم بالفعل لهذه الطريقة. راجع طلباتك قبل إعادة الإرسال.',
        'payment_currency_mismatch' => 'عملة الحساب لا تتطابق مع عملة الطلب.',
        'payment_delivery_unconfirmed' =>
          'يلزم تحديد رسوم التوصيل قبل إرسال إثبات التحويل.',
        'payment_method_not_found' ||
        'payment_destination_invalid' ||
        'payment_ledger_required' =>
          'طريقة الدفع غير متاحة حالياً. حدّث القائمة واختر طريقة معتمدة.',
        'offline_transfer_requires_server_contract' => 'التحويل في مساحة مرتبطة بالسيرفر يتطلب إصدار الفاتورة ومراجعتها عبر السيرفر. بياناتك لم تُرسل.',
        'online_transfer_requires_invoice' => 'التحويل عبر السيرفر متاح من صفحة الفاتورة بعد إصدارها. لن تُرسل بيانات دفع غير مدعومة.',
        _ => 'تعذر إرسال الطلب. تحقق من البيانات وحاول مرة أخرى.',
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _paymentError(String message) => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('راجع البيانات'),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('حسناً'),
        ),
      ],
    ),
  );

  Future<Map<String, dynamic>?> _reviewCloudQuote(
    String company,
    String warehouse,
    DeliveryQuote delivery,
  ) async {
    final actor = ref.read(sessionProvider).asData?.value;
    final db = ref.read(localDatabaseProvider).asData?.value;
    final selected = ref
        .read(
          approvedDeliveryCategoriesProvider((company: company, admin: false)),
        )
        .asData
        ?.value
        .where((c) => c.id == delivery.tierId)
        .firstOrNull;
    if (selected == null || selected.revision < 1) {
      throw StateError('server_delivery_category_required');
    }
    final coupon = _coupon.text.trim();
    final addressId = _addressId;
    final payment = _method;
    final quote = await ref
        .read(commerceRepositoryProvider)
        .prepareCheckoutQuote(
          companyId: company,
          warehouseId: warehouse,
          category: selected,
          couponCode: coupon.isEmpty ? null : coupon,
        );
    bool current() =>
        mounted &&
        identical(actor, ref.read(sessionProvider).asData?.value) &&
        identical(db, ref.read(localDatabaseProvider).asData?.value) &&
        ref.read(selectedCompanyProvider) == company &&
        ref.read(selectedWarehouseProvider) == warehouse &&
        _tierId == selected.id &&
        _coupon.text.trim() == coupon &&
        _addressId == addressId &&
        _method == payment;
    if (!mounted || !current()) return null;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => AlertDialog(
        title: const Text('راجع إجمالي السيرفر قبل إنشاء الطلب'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('العملة: ${quote['currency']}'),
              Text(
                'البضائع: ${_CheckoutPanelState._money(quote['subtotalMinor'] as int, selected.currency)}',
              ),
              Text(
                'الخصم: ${_CheckoutPanelState._money(quote['discountMinor'] as int, selected.currency)}',
              ),
              Text(
                'التوصيل: ${selected.nameAr} · ${_CheckoutPanelState._money(selected.feeMinor, selected.currency)}',
              ),
              Text(
                'صافي الفاتورة: ${_CheckoutPanelState._money(quote['netMinor'] as int, selected.currency)}',
              ),
              Text(
                'الضريبة: ${_CheckoutPanelState._money(quote['taxMinor'] as int, selected.currency)}',
              ),
              Text(
                'الإجمالي النهائي: ${_CheckoutPanelState._money(quote['totalMinor'] as int, selected.currency)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const Text(
                'التوصيل بند خدمة داخل الإجمالي وليس إضافة ثانية. إذا تغير السعر أو الضريبة قبل الحفظ سيُطلب منك مراجعة جديدة؛ تأكيد الطلب ليس إثبات سداد.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('إلغاء دون إرسال'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('اعتماد هذا المبلغ وإرسال الطلب'),
          ),
        ],
      ),
    );
    return accepted == true && current() ? quote : null;
  }
}
