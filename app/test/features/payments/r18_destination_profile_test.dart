import 'package:app/features/payments/payment_destination_profile.dart';
import 'package:app/features/payments/payment_destination_profile_dialog.dart';
import 'package:app/features/payments/payment_destination_projection.dart';
import 'package:app/features/payments/payment_proofs_repository.dart';
import 'package:app/features/catalog/catalog_upload_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('public account is opt-in and hidden settings emit no account data', () {
    const p = PaymentDestinationProfile(
      publicAccount: 'TEST-ONLY-0001',
      accountHolder: 'isolated fixture',
      showAccount: false,
      showProvider: false,
      showInstructions: false,
    );
    final out = p.publicFields(legacyInstructions: '');
    expect(out['public_account'], '');
    expect(out['account_holder'], '');
    expect(out['destination_name'], '');
    expect(out['public_instructions'], '');
  });
  test('profile follows stable destination without changing financial method fields', () {
    final method = {
      'company_id': 'isolated',
      'destination_id': 'bank-1',
      'status': 'unpaid',
      'ledger_account_id': 'private',
    };
    final destination = {
      'id': 'bank-1',
      '_company': 'isolated',
      'bank_name': 'old',
      'customer_display': const PaymentDestinationProfile(
        displayName: 'new',
        publicAccount: 'TEST-ONLY-0001',
        accountHolder: 'Fixture',
        showAccount: true,
        referenceLabel: 'مرجع البنك',
        revision: 2,
      ).toJson(),
    };
    final public = PaymentDestinationProjection.display(method, destination);
    final option = PaymentMethodOption.fromJson(public);
    expect(option.destinationName, 'new');
    expect(option.publicAccount, 'TEST-ONLY-0001');
    expect(option.referenceLabel, 'مرجع البنك');
    expect(public.containsKey('revision'), false);
    expect(public.containsKey('ledger_account_id'), false);
    expect(method['status'], 'unpaid');
  });
  test('legacy response keeps reference mandatory label default', () {
    final option = PaymentMethodOption.fromJson({});
    expect(option.publicAccount, '');
    expect(option.referenceLabel, 'مرجع التحويل');
  });
  testWidgets(
    'administrator can edit and save display flags without editing ledger or currency',
    (tester) async {
      PaymentDestinationProfile? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showDialog<PaymentDestinationProfile>(
                    context: context,
                    builder: (_) => const PaymentDestinationProfileDialog(
                      profile: PaymentDestinationProfile(
                        displayName: 'original',
                        revision: 3,
                      ),
                      local: true,
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'اسم البنك أو المحفظة'),
        'بنك رقم 1',
      );
      await tester.tap(find.text('نشر حساب الشركة للتحويل'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'رقم حساب الشركة المستفيد'),
        'TEST-ONLY-0001',
      );
      expect(find.text('ledger_account_id'), findsNothing);
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(result?.displayName, 'بنك رقم 1');
      expect(result?.showAccount, true);
      expect(result?.publicAccount, 'TEST-ONLY-0001');
      expect(result?.revision, 3);
    },
  );
  Map<String, dynamic> session(String key) => {
    'method': 'PUT',
    'storageKey': key,
    'maxBytes': 4194304,
    'expiresAt': DateTime.now()
        .toUtc()
        .add(const Duration(minutes: 5))
        .toIso8601String(),
    'headers': {'content-type': 'image/png'},
    'uploadUrl': 'https://storage.invalid/$key?sig=isolated',
    'publicUrl': 'https://cdn.invalid/$key',
  };
  test('company session accepts exact company purpose destination prefix', () {
    final parsed = CatalogUploadSession.parse(
      session('company-media/c/bank/b1/asset'),
      companyId: 'c',
      productId: 'b1',
      mimeType: 'image/png',
      byteSize: 32,
      scopePrefix: 'company-media/c/bank/b1/',
    );
    expect(parsed.storageKey, 'company-media/c/bank/b1/asset');
  });
  for (final key in [
    'company-media/other/bank/b1/asset',
    'company-media/c/wallet/b1/asset',
    'company-media/c/bank/other/asset',
    'company-media/c/bank/b1/../asset',
  ]) {
    test(
      'company session rejects wrong or traversal scope $key',
      () => expect(
        () => CatalogUploadSession.parse(
          session(key),
          companyId: 'c',
          productId: 'b1',
          mimeType: 'image/png',
          byteSize: 32,
          scopePrefix: 'company-media/c/bank/b1/',
        ),
        throwsFormatException,
      ),
    );
  }
}
