part of 'delivery_categories_repository.dart';

extension DeliveryCategoryDecisionReview on DeliveryCategoriesRepository {
  Future<String> reviewDecision(String company, String id) =>
      _work(company, () async {
        final store = LocalEntityStore(
          await ref.read(localDatabaseProvider.future),
        );
        final candidates = pending(company)
            .where((r) => r['id'] == id)
            .toList();
        if (candidates.length != 1) {
          throw StateError('delivery_category_intent_changed');
        }
        final intent = candidates.single;
        if (local(company) ||
            store.database.requiresRestoreReview ||
            !ref.read(networkSettingsProvider).allowsNetwork ||
            intent['api_destination'] !=
                requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl)) {
          throw StateError('shipping_decision_review_quarantined');
        }
        final input = Map<String, dynamic>.from(intent['request'] as Map);
        final decision = await CommandDecision.fetch(
          ref.read(dioProvider),
          company: company,
          actor: ref.read(sessionProvider).asData!.value!.id,
          family: 'shipping',
          resource: intent['category_id'] as String,
          action: 'save',
          key: id,
          input: input,
        );
        if (intent['api_destination'] !=
            requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl)) {
          throw StateError('command_destination_changed_during_review');
        }
        if (decision['outcome'] == 'applied') {
          final result = Map<String, dynamic>.from(decision['result'] as Map);
          _validateAck(intent, input, result);
        }
        persistCommandDecision(
          store,
          type: 'delivery_category_intent',
          intent: intent,
          decision: decision,
        );
        ref.invalidate(approvedDeliveryCategoriesProvider);
        return decision['outcome'] as String;
      }, admin: true);
  List<Map<String, dynamic>> decisionHistory(String company) {
    if (!allowed(company, admin: true)) return [];
    final db = ref.read(localDatabaseProvider).asData?.value;
    if (db == null) return [];
    return LocalEntityStore(db)
        .list('delivery_category_intent')
        .where(
          (r) =>
              r['company_id'] == company &&
              r['actor_id'] == ref.read(sessionProvider).asData?.value?.id &&
              r['terminal_decision'] is Map,
        )
        .toList();
  }

  void _validateAck(
    Map<String, dynamic> intent,
    Map<String, dynamic> input,
    Map<String, dynamic>? response,
  ) {
    if (response == null ||
        response['id'] != intent['category_id'] ||
        response['company_id'] != intent['company_id'] ||
        response['revision'] != input['expectedRevision'] + 1 ||
        response['fee_minor'] != input['feeMinor'] ||
        response['currency'] != input['currency'] ||
        response['name_ar'] != input['nameAr'].toString().trim() ||
        response['service_variant_id'] != input['serviceVariantId'] ||
        response['revenue_account_id'] != input['revenueAccountId'] ||
        response['is_active'] != (input['active'] == true ? 1 : 0)) {
      throw const FormatException('shipping_ack_mismatch');
    }
  }
}
