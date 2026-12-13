part of 'aftercare_settlement_repository.dart';

extension AftercareDecisionReview on AftercareSettlementRepository {
  Future<String> reviewDecision(String company, String order, String id) =>
      _work(company, ['orders:write', 'accounting:read'], () async {
        final store = LocalEntityStore(
          await ref.read(localDatabaseProvider.future),
        );
        final candidates = pending(
          company,
          order,
        ).where((r) => r['id'] == id).toList();
        if (candidates.length != 1) {
          throw StateError('aftercare_pending_changed');
        }
        final intent = candidates.single;
        if (intent['local'] != false ||
            local(store, company) ||
            store.database.requiresRestoreReview ||
            !ref.read(networkSettingsProvider).allowsNetwork ||
            intent['api_destination'] !=
                requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl)) {
          throw StateError('aftercare_decision_review_quarantined');
        }
        final decision = await CommandDecision.fetch(
          ref.read(dioProvider),
          company: company,
          actor: _actor()!.id,
          family: 'aftercare',
          resource: order,
          action: intent['action'] as String,
          key: id,
          input: Map<String, dynamic>.from(intent['request'] as Map),
        );
        if (intent['api_destination'] !=
            requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl)) {
          throw StateError('command_destination_changed_during_review');
        }
        if (decision['outcome'] == 'applied') {
          final result = decision['result'] as Map;
          if (result['companyId'] != company || result['orderId'] != order) {
            throw const FormatException('aftercare_ack_mismatch');
          }
        }
        persistCommandDecision(
          store,
          type: 'aftercare_intent',
          intent: intent,
          decision: decision,
        );
        ref.invalidate(aftercareSummaryProvider);
        ref.invalidate(ordersProvider);
        ref.invalidate(orderDetailProvider(order));
        return decision['outcome'] as String;
      });
  List<Map<String, dynamic>> decisionHistory(String company, String order) {
    if (!allowed(company, ['orders:write', 'accounting:read'])) return [];
    final db = ref.read(localDatabaseProvider).asData?.value;
    if (db == null) return [];
    return LocalEntityStore(db)
        .list('aftercare_intent')
        .where(
          (r) =>
              r['company_id'] == company &&
              r['order_id'] == order &&
              r['actor_id'] == _actor()?.id &&
              r['terminal_decision'] is Map,
        )
        .toList();
  }
}
