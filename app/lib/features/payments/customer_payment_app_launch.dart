part of 'customer_payment_proof_section.dart';

// ignore_for_file: invalid_use_of_protected_member
extension _ScopedPaymentAppLaunch on _CustomerPaymentProofSectionState {
  Future<void> _launchPaymentApp(String methodId, int amountMinor) async {
    if (_launching || _sending || !widget.onlineAllowed || widget.localMode) {
      return;
    }
    final actor = ref.read(sessionProvider).asData?.value;
    final db = ref.read(localDatabaseProvider).asData?.value;
    final company = widget.companyId,
        invoice = widget.invoiceId,
        currency = widget.currency;
    final token = db?.networkFenceToken;
    final destination = requireValidApiBaseUrl(
      ref.read(dioProvider).options.baseUrl,
    );
    bool current() {
      try {
        return mounted &&
            actor != null &&
            actor.isActive &&
            !actor.isGuest &&
            !actor.isLocalOnly &&
            !actor.mustChangePassword &&
            identical(actor, ref.read(sessionProvider).asData?.value) &&
            identical(db, ref.read(localDatabaseProvider).asData?.value) &&
            db != null &&
            !db.isClosed &&
            !db.requiresRestoreReview &&
            !db.isMaintenanceActive &&
            identical(token, db.networkFenceToken) &&
            widget.companyId == company &&
            widget.invoiceId == invoice &&
            widget.currency == currency &&
            ref.read(selectedCompanyProvider) == company &&
            widget.onlineAllowed &&
            !widget.localMode &&
            ref.read(networkSettingsProvider).allowsNetwork &&
            destination ==
                requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl);
      } catch (_) {
        return false;
      }
    }

    if (!mounted || !current()) return;
    if (ref
        .read(paymentIntentsRepositoryProvider)
        .pendingLaunches(company, invoice)
        .isNotEmpty) {
      return;
    }
    setState(() => _launching = true);
    try {
      final method =
          (await ref.read(paymentProofsRepositoryProvider).methods(company))
              .methods
              .where((m) => m.id == methodId)
              .firstOrNull;
      if (!mounted || !current()) return;
      if (method == null || method.currency != currency) {
        throw StateError('payment_method_changed');
      }
      if (method.appUrl.isNotEmpty || method.storeUrl.isNotEmpty) {
        final opened = await AppLaunchConnector.openConfigured(
          appUrl: method.appUrl,
          storeUrl: method.storeUrl,
        );
        if (!mounted || !current()) return;
        if (!opened) throw StateError('payment_app_unavailable');
        return;
      }
      final intent = await ref
          .read(paymentIntentsRepositoryProvider)
          .create(companyId: company, invoiceId: invoice, methodId: methodId);
      if (!mounted || !current()) return;
      if (intent.currency != currency ||
          intent.amountMinor != amountMinor ||
          intent.status != 'awaiting_user_action') {
        throw StateError('payment_intent_requires_reconciliation');
      }
      final candidates = await AppLaunchConnector.discover(const []);
      if (!mounted || !current()) return;
      if (candidates.isEmpty) {
        showAutoSnack(context, 'لا يوجد تكامل تطبيق معتمد؛ لا تنشئ محاولة دفع بديلة، وراجع وسيلة التحويل مع الشركة.',);
        return;
      }
      final candidate = await showModalBottomSheet<AppLaunchCandidate>(
        context: context,
        builder: (context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('اختر تطبيق الدفع'),
              ),
              for (final item in candidates)
                ListTile(
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: Text(item.label),
                  onTap: () => Navigator.pop(context, item),
                ),
            ],
          ),
        ),
      );
      if (candidate == null || !mounted || !current()) return;
      await ref
          .read(paymentIntentsRepositoryProvider)
          .createAttempt(
            invoiceId: invoice,
            companyId: company,
            intentId: intent.id,
            packageName: candidate.packageName,
          );
      if (!mounted || !current()) return;
      _activePaymentReturn = (
        id: intent.id,
        nonce: intent.nonce,
        current: current,
      );
      await AppLaunchConnector.launch(
        candidate: candidate,
        methodId: methodId,
        intentId: intent.id,
        nonce: intent.nonce,
        orderId: invoice,
        invoiceId: invoice,
        amountMinor: intent.amountMinor,
        currency: intent.currency,
      );
      if (mounted && current()) {
        showAutoSnack(context, 'فُتح التطبيق؛ لا يثبت ذلك تحصيلاً، ولا يُعاد الإطلاق عند الشك قبل المطابقة.',);
      }
    } catch (_) {
      if (mounted && current()) {
        showAutoSnack(context, 'لم يُؤكد إطلاق الدفع. قد توجد محاولة محفوظة؛ لا تكررها أو تبدّل وسيلتها قبل مراجعة الأدلة.',);
      }
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  Future<void> _handleScopedPaymentReturn(Uri uri) async {
    final active = _activePaymentReturn;
    if (active == null ||
        !active.current() ||
        uri.scheme != 'alaberpay' ||
        uri.host != 'return' ||
        uri.path != '/payment' ||
        uri.queryParameters['intent_id'] != active.id ||
        uri.queryParameters['nonce'] != active.nonce) {
      return;
    }
    _activePaymentReturn = null;
    try {
      await ref
          .read(paymentIntentsRepositoryProvider)
          .returned(companyId: widget.companyId, intentId: active.id);
    } catch (_) {
      /* Return is not proof; reconciliation remains required. */
    }
    if (mounted && active.current()) {
      showAutoSnack(context, 'سُجلت العودة المرتبطة بالمحاولة؛ يبقى التحصيل بانتظار المطابقة المحاسبية.',);
    }
  }
}
