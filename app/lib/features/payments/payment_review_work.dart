part of 'payment_proofs_repository.dart';

extension _PaymentReviewWork on PaymentProofsRepository {
  Future<PaymentReviewAcknowledgement> _reviewAcknowledged({
    required String companyId,
    required String proofId,
    required String decision,
    required String? reason,
    required bool verifiedReceived,
    required String receivedReference,
    required PaymentReviewExpectation? expected,
  }) {
    final scope = ref;
    final actor = scope?.read(sessionProvider).asData?.value;
    final database = scope?.read(localDatabaseProvider).asData?.value;
    if (scope == null ||
        actor == null ||
        database == null ||
        expected == null) {
      return Future.error(StateError('payment_review_context_required'));
    }
    expected.validate(
      proofId,
      actor.id,
      decision,
      verifiedReceived,
      receivedReference,
      reason,
    );
    if (decision == 'accepted') {
      PaymentProofInput.reference(receivedReference, received: true);
    }
    final network = scope.read(networkSettingsProvider);
    final base = normalizeApiBaseUrl(_dio.options.baseUrl);
    final service = local;
    bool current() {
      try {
        return !scope.read(sessionProvider).isLoading &&
            !scope.read(localDatabaseProvider).isLoading &&
            !scope.read(sessionProvider).hasError &&
            !scope.read(localDatabaseProvider).hasError &&
            actor.isActive &&
            !actor.isGuest &&
            !actor.mustChangePassword &&
            actor.hasPermissionFor(companyId, 'payments:write') &&
            identical(actor, scope.read(sessionProvider).asData?.value) &&
            identical(
              database,
              scope.read(localDatabaseProvider).asData?.value,
            ) &&
            scope.read(selectedCompanyProvider) == companyId &&
            identical(network, scope.read(networkSettingsProvider)) &&
            identical(_dio, scope.read(dioProvider)) &&
            identical(service, local) &&
            base != null &&
            base == normalizeApiBaseUrl(_dio.options.baseUrl);
      } catch (_) {
        return false;
      }
    }

    if (!current()) {
      return Future.error(StateError('payment_review_context_changed'));
    }
    return runRepositoryWork(scope, () async {
      final localMode = await service!.isLocal(companyId);
      if (!current()) throw StateError('payment_review_context_changed');
      if (localMode) {
        final store = LocalEntityStore(database);
        PaymentReviewAcknowledgement.localProof(
          store.get('payment_proof', '$companyId:$proofId'),
          companyId,
          expected,
        );
        // Preserve the existing independent reviewer and manual statement checks,
        // transaction, receipt numbering and accounting implementation unchanged.
        await service.review(
          companyId,
          proofId,
          decision,
          reason,
          verifiedReceived: verifiedReceived,
          receivedReference: receivedReference,
        );
        if (!current()) throw StateError('payment_review_context_changed');
        final proof = store.get('payment_proof', '$companyId:$proofId');
        final voucher = decision == 'accepted'
            ? store.get('receipt_voucher', '$companyId:${proof?['receipt_id']}')
            : null;
        return PaymentReviewAcknowledgement.local(
          company: companyId,
          expected: expected,
          decision: decision,
          actor: actor.id,
          reference: receivedReference,
          reason: reason,
          proof: proof,
          collection: decision == 'accepted'
              ? store.get('local_collection', '$companyId:proof:$proofId')
              : null,
          voucher: voucher,
          journal: voucher == null
              ? null
              : store.get('catalog_journal_entry', '${voucher['journal_id']}'),
        );
      }
      if (actor.isLocalOnly || !network.allowsNetwork) {
        throw StateError('payment_review_online_authority_required');
      }
      Future<PaymentReviewAcknowledgement> send() => awaitPaymentReviewReply(
        company: companyId,
        expected: expected,
        decision: decision,
        reason: reason,
        isCurrent: current,
        send: () async => (await _dio.post<Object?>(
          '/companies/${Uri.encodeComponent(companyId)}/payment-proofs/${Uri.encodeComponent(proofId)}/review',
          options: Options(followRedirects: false),
          data: {
            'decision': decision,
            if (decision == 'accepted') ...{
              'verifiedReceived': verifiedReceived,
              'receivedReference': receivedReference.trim(),
            },
            if (reason != null && reason.trim().isNotEmpty)
              'reason': reason.trim(),
          },
        )).data,
      );
      if (decision != 'accepted') return send();
      return awaitLinkedPaymentReadback(
        company: companyId,
        expected: expected,
        actor: actor.id,
        reference: receivedReference,
        isCurrent: current,
        send: send,
        read: () async => (await _dio.get<Object?>(
          '/companies/${Uri.encodeComponent(companyId)}/payment-proofs/${Uri.encodeComponent(proofId)}/readback',
          options: Options(followRedirects: false),
        )).data,
      );
    }, isAllowed: current);
  }
}
