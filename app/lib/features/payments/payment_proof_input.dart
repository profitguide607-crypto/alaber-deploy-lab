import 'dart:convert';

import '../../core/widgets/image_reference_field.dart';
import '../catalog/catalog_image_content.dart';

/// Customer-supplied claims only. Never changes a payment status or posts money.
abstract final class PaymentProofInput {
  static String reference(String value, {bool received = false}) {
    final normalized = value.trim();
    if (normalized.length < (received ? 3 : 2) ||
        normalized.length > 160 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(normalized)) {
      throw StateError(
        received
            ? 'payment_actual_receipt_verification_required'
            : 'payment_reference_invalid',
      );
    }
    return normalized;
  }

  static void requireIndependentReviewer(
    Map<String, dynamic> proof,
    String actor,
  ) {
    final owner = proof['owner_account_id'];
    if (owner is! String ||
        owner.trim().isEmpty ||
        actor.trim().isEmpty ||
        owner == actor) {
      throw StateError('payment_submitter_cannot_review');
    }
  }

  static int amount(Object? requested, Object? outstanding) {
    if (outstanding is! int ||
        outstanding <= 0 ||
        outstanding > 9007199254740991) {
      throw StateError('payment_outstanding_invalid');
    }
    final value = requested ?? outstanding;
    if (value is! int || value <= 0 || value > outstanding) {
      throw StateError('payment_amount_invalid');
    }
    return value;
  }

  static Map<String, dynamic> details(
    Map<String, dynamic> policy, {
    String senderAccount = '',
    String attachment = '',
  }) {
    final sender = senderAccount.trim();
    if (sender.length > 160 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(sender) ||
        (policy['requireSenderAccount'] == true && sender.length < 2)) {
      throw StateError('payment_sender_account_required');
    }
    if ((policy['requireAttachment'] == true && attachment.isEmpty) ||
        (attachment.isNotEmpty &&
            (!attachment.startsWith('data:image/') ||
                validateImageReference(attachment, allowLocal: true) !=
                    null))) {
      throw StateError('payment_proof_attachment_invalid');
    }
    return {
      'sender_account': sender,
      'attachment_image': attachment,
      'requirements_revision': policy['revision'] ?? 0,
    };
  }

  static Future<void> verifyAttachment(String value) async {
    if (value.isEmpty) return;
    final match = RegExp(
      r'^data:(image/(?:png|jpeg|webp));base64,([A-Za-z0-9+/=]+)$',
    ).firstMatch(value);
    if (match == null) throw StateError('payment_proof_attachment_invalid');
    await verifyCatalogImageContent(base64Decode(match[2]!), match[1]!);
  }
}
