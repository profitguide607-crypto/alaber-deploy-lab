import 'package:app/features/payments/payment_proof_details_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Form-only checks. No repository, invoice, upload or payment is invoked.
void main() {
  testWidgets(
    'company-required sender and attachment are visible and enforced',
    (tester) async {
      final sender = TextEditingController(),
          attachment = TextEditingController();
      final form = GlobalKey<FormState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Form(
                key: form,
                child: PaymentProofDetailsFields(
                  sender: sender,
                  attachment: attachment,
                  enabled: true,
                  requireSender: true,
                  requireAttachment: true,
                ),
              ),
            ),
          ),
        ),
      );
      expect(form.currentState!.validate(), false);
      await tester.pump();
      expect(find.text('حساب المرسل مطلوب'), findsOneWidget);
      expect(find.text('صورة إشعار التحويل مطلوبة'), findsOneWidget);
      sender.text = '1234';
      await tester.pump();
      expect(form.currentState!.validate(), false);
      await tester.pumpWidget(const SizedBox());
      sender.dispose();
      attachment.dispose();
    },
  );
  testWidgets('partial amount uses minor units and refuses excess balance', (
    tester,
  ) async {
    final sender = TextEditingController(),
        attachment = TextEditingController(),
        amount = TextEditingController(text: '15.01');
    final form = GlobalKey<FormState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Form(
              key: form,
              child: PaymentProofDetailsFields(
                sender: sender,
                attachment: attachment,
                enabled: true,
                amount: amount,
                minorUnit: 2,
                outstanding: 1500,
                currency: 'USD',
              ),
            ),
          ),
        ),
      ),
    );
    expect(form.currentState!.validate(), false);
    await tester.pump();
    amount.text = '5.00';
    expect(form.currentState!.validate(), true);
    await tester.pumpWidget(const SizedBox());
    sender.dispose();
    attachment.dispose();
    amount.dispose();
  });
}
