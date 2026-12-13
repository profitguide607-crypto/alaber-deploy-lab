import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/session_providers.dart';
import 'local_payment_service.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/networking/api_client.dart';
import 'payment_review_acknowledgement.dart';
import 'payment_proof_readback.dart';
import 'payment_proof_input.dart';
part 'payment_review_work.dart';

class PaymentMethodOption {
  const PaymentMethodOption({
    required this.id,
    required this.transferType,
    required this.publicLabel,
    required this.publicInstructions,
    required this.currency,
    this.appUrl = '',
    this.storeUrl = '',
    this.iconUrl = '',
    this.destinationName = '',
    this.publicAccount = '',
    this.accountHolder = '',
    this.referenceLabel = 'مرجع التحويل',
    this.requireSenderAccount = false,
    this.requireAttachment = false,
    this.qrImage = '',
  });

  final String appUrl, storeUrl, iconUrl, destinationName;
  final String publicAccount, accountHolder, referenceLabel;
  final bool requireSenderAccount, requireAttachment;
  final String qrImage;
  final String id;
  final String transferType;
  final String publicLabel;
  String get displayLabel =>
      destinationName.isEmpty || destinationName == publicLabel
      ? publicLabel
      : '$destinationName · $publicLabel';
  final String publicInstructions;
  final String currency;

  factory PaymentMethodOption.fromJson(Map<String, dynamic> json) =>
      PaymentMethodOption(
        requireSenderAccount: json['require_sender_account'] == true,
        requireAttachment: json['require_attachment'] == true,
        qrImage: '${json['qr_image'] ?? ''}',
        publicAccount: json['public_account']?.toString() ?? '',
        accountHolder: json['account_holder']?.toString() ?? '',
        referenceLabel: json['reference_label']?.toString() ?? 'مرجع التحويل',
        iconUrl: json['icon_url']?.toString() ?? '',
        destinationName: json['destination_name']?.toString() ?? '',
        appUrl: json['app_url']?.toString() ?? '',
        storeUrl: json['store_url']?.toString() ?? '',
        id: json['id']?.toString() ?? '',
        transferType: json['transfer_type']?.toString() ?? '',
        publicLabel: json['public_label']?.toString() ?? '',
        publicInstructions: json['public_instructions']?.toString() ?? '',
        currency: json['currency']?.toString() ?? '',
      );
}

class PaymentMethodsResponse {
  const PaymentMethodsResponse({
    required this.retentionConfigured,
    required this.retentionDays,
    required this.methods,
  });

  final bool retentionConfigured;
  final int? retentionDays;
  final List<PaymentMethodOption> methods;

  factory PaymentMethodsResponse.fromJson(Map<String, dynamic> json) =>
      PaymentMethodsResponse(
        retentionConfigured: json['retentionConfigured'] == true,
        retentionDays: (json['retentionDays'] as num?)?.toInt(),
        methods: (json['methods'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (item) =>
                  PaymentMethodOption.fromJson(item.cast<String, dynamic>()),
            )
            .toList(growable: false),
      );
}

class PaymentProof {
  const PaymentProof({
    required this.id,
    required this.invoiceId,
    required this.reference,
    required this.amountMinor,
    required this.currency,
    required this.status,
    this.customerId = '',
    this.methodId = '',
    this.remoteBankId,
    this.remoteWalletId,
    this.methodLabel = '',
    this.destinationAccount = '',
    this.reviewReason,
    this.submittedAt,
    this.senderAccount = '',
    this.attachment = '',
    this.submittedBy = '',
    this.transferType = '',
    this.destinationType = '',
    this.destinationId = '',
  });

  final String id;
  final String invoiceId;
  final String reference;
  final int amountMinor;
  final String currency;
  final String status;
  final String customerId;
  final String methodId;
  final String? remoteBankId, remoteWalletId;
  final String methodLabel;
  final String destinationAccount;
  final String? reviewReason;
  final String? submittedAt;
  final String senderAccount, attachment;
  final String submittedBy, transferType, destinationType, destinationId;

  factory PaymentProof.fromJson(Map<String, dynamic> json) => PaymentProof(
    id: json['id']?.toString() ?? '',
    invoiceId: (json['invoice_id'] ?? json['invoiceId'])?.toString() ?? '',
    reference: json['reference']?.toString() ?? '',
    amountMinor: (json['amount_minor'] ?? json['amountMinor']) is int
        ? (json['amount_minor'] ?? json['amountMinor']) as int
        : 0,
    currency: json['currency']?.toString() ?? '',
    status: json['status']?.toString() ?? 'pending',
    customerId: (json['customer_id'] ?? json['customerId'])?.toString() ?? '',
    methodId: (json['method_id'] ?? json['methodId'])?.toString() ?? '',
    remoteBankId: json['destination_bank_id'] as String?,
    remoteWalletId: json['destination_wallet_id'] as String?,
    destinationAccount: '${json['destination_account'] ?? ''}',
    methodLabel:
        (json['public_label'] ?? json['methodLabel'])?.toString() ?? '',
    reviewReason: json['review_reason']?.toString(),
    submittedAt: json['submitted_at']?.toString(),
    submittedBy: '${json['submitted_by'] ?? json['owner_account_id'] ?? ''}',
    transferType:
        '${json['transfer_type'] ?? (json['destination_type'] == 'bank_account'
                ? 'bank_transfer'
                : json['destination_type'] == 'wallet_account'
                ? 'wallet_transfer'
                : '')}',
    destinationType: '${json['destination_type'] ?? ''}',
    destinationId: '${json['destination_id'] ?? ''}',
    senderAccount: '${json['sender_account'] ?? ''}',
    attachment: '${json['attachment_image'] ?? ''}',
  );
}

class PaymentProofsRepository {
  PaymentProofsRepository(this._dio, [this.ref]);
  final Ref? ref;
  LocalPaymentService? get local => ref?.read(localPaymentServiceProvider);
  Future<bool> isLocal(String company) async =>
      await local?.isLocal(company) ?? false;
  final Dio _dio;

  Future<PaymentMethodsResponse> methods(String companyId) async {
    if (await isLocal(companyId)) {
      return PaymentMethodsResponse.fromJson({
        'retentionConfigured': true,
        'retentionDays': null,
        'methods': await local!.methods(companyId),
      });
    }
    final response = await _dio.get<Map<String, dynamic>>(
      '/companies/${Uri.encodeComponent(companyId)}/payment-methods',
    );
    return PaymentMethodsResponse.fromJson(response.data ?? const {});
  }

  Future<List<PaymentProof>> customerProofs(
    String companyId,
    String invoiceId,
  ) async {
    if (await isLocal(companyId)) {
      return (await local!.proofs(
        companyId,
        orderId: invoiceId,
      )).map(PaymentProof.fromJson).toList();
    }
    final response = await _dio.get<List<dynamic>>(
      '/companies/${Uri.encodeComponent(companyId)}/payment-proofs/mine',
      queryParameters: {'invoiceId': invoiceId},
    );
    return _proofList(response.data);
  }

  Future<List<PaymentProof>> pendingProofs(String companyId) async {
    if (await isLocal(companyId)) {
      return (await local!.proofs(
        companyId,
        pending: true,
      )).map(PaymentProof.fromJson).toList();
    }
    final response = await _dio.get<List<dynamic>>(
      '/companies/${Uri.encodeComponent(companyId)}/payment-proofs',
      queryParameters: {'status': 'pending'},
    );
    return _proofList(response.data);
  }

  Future<PaymentProof> submit({
    required String companyId,
    required String invoiceId,
    required String methodId,
    required String reference,
    int? amountMinor,
    String senderAccount = '',
    String attachment = '',
  }) async {
    if (await isLocal(companyId)) {
      return PaymentProof.fromJson(
        await local!.submit(
          companyId,
          invoiceId,
          methodId,
          reference,
          amountMinor: amountMinor,
          senderAccount: senderAccount,
          attachment: attachment,
        ),
      );
    }
    if (amountMinor != null ||
        senderAccount.isNotEmpty ||
        attachment.isNotEmpty) {
      throw StateError('server_extended_proof_contract_required');
    }
    final response = await _dio.post<Map<String, dynamic>>(
      '/companies/${Uri.encodeComponent(companyId)}/payment-proofs',
      data: {
        'invoiceId': invoiceId,
        'methodId': methodId,
        'reference': reference.trim(),
      },
    );
    return PaymentProof.fromJson(response.data ?? const {});
  }

  Future<PaymentReviewAcknowledgement> review({
    required String companyId,
    required String proofId,
    required String decision,
    String? reason,
    bool verifiedReceived = false,
    String receivedReference = '',
    PaymentReviewExpectation? expected,
  }) => _reviewAcknowledged(
    companyId: companyId,
    proofId: proofId,
    decision: decision,
    reason: reason,
    verifiedReceived: verifiedReceived,
    receivedReference: receivedReference,
    expected: expected,
  );

  List<PaymentProof> _proofList(List<dynamic>? rows) => (rows ?? const [])
      .whereType<Map>()
      .map((row) => PaymentProof.fromJson(row.cast<String, dynamic>()))
      .toList(growable: false);
}

final paymentProofsRepositoryProvider = Provider<PaymentProofsRepository>(
  (ref) => PaymentProofsRepository(ref.watch(dioProvider), ref),
);

final paymentMethodsProvider =
    FutureProvider.family<PaymentMethodsResponse, String>((ref, companyId) {
      ref.watch(paymentDataRevisionProvider);
      ref.watch(sessionProvider);
      return ref.watch(paymentProofsRepositoryProvider).methods(companyId);
    });

final customerPaymentProofsProvider =
    FutureProvider.family<List<PaymentProof>, (String, String)>((ref, key) {
      ref.watch(paymentDataRevisionProvider);
      ref.watch(sessionProvider);
      return ref
          .watch(paymentProofsRepositoryProvider)
          .customerProofs(key.$1, key.$2);
    });

final pendingPaymentProofsProvider =
    FutureProvider.family<List<PaymentProof>, String>((ref, companyId) {
      ref.watch(paymentDataRevisionProvider);
      ref.watch(sessionProvider);
      return ref
          .watch(paymentProofsRepositoryProvider)
          .pendingProofs(companyId);
    });
