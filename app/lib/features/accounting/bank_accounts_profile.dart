part of 'bank_accounts_screen.dart';

extension _BankDestinationProfile on _BankAccountsScreenState {
  Future<void> _editProfile(
    String company,
    String kind,
    String id,
    BankAccountsStrings s,
  ) async {
    final actor = ref.read(sessionProvider).asData?.value;
    final selected = ref.read(selectedCompanyProvider);
    _refreshState(() => _saving = true);
    try {
      final repository = ref.read(paymentDestinationProfileRepositoryProvider);
      final local = await ref
          .read(paymentDestinationStoreProvider)
          .isLocal(company);
      final profile = await repository.get(company, kind, id);
      if (!mounted ||
          !identical(actor, ref.read(sessionProvider).asData?.value) ||
          selected != ref.read(selectedCompanyProvider)) {
        return;
      }
      final result = await showDialog<PaymentDestinationProfile>(
        context: context,
        builder: (_) => PaymentDestinationProfileDialog(
          profile: profile,
          local: local,
          uploadImage: local
              ? null
              : (bytes, mime, name) => ref
                    .read(companyMediaUploaderProvider)
                    .upload(company, kind, id, bytes, mime, name),
        ),
      );
      if (result == null ||
          !mounted ||
          !identical(actor, ref.read(sessionProvider).asData?.value) ||
          selected != ref.read(selectedCompanyProvider)) {
        return;
      }
      await repository.save(company, kind, id, result);
      ref.invalidate(bankAccountsProvider(company));
      ref.invalidate(walletAccountsProvider(company));
      ref.invalidate(adminPaymentMethodsProvider(company));
      if (mounted) {
        showAutoSnack(context, s.updated);
      }
    } catch (_) {
      if (mounted) {
        showAutoSnack(context, 'تعذر حفظ بيانات الوجهة. أعد تحميلها وراجع الصلاحيات والاتصال.',);
      }
    } finally {
      if (mounted) _refreshState(() => _saving = false);
    }
  }
}
