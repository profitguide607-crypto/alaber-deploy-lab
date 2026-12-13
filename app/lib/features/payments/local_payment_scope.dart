part of 'local_payment_service.dart';

class LocalPaymentService extends _LocalPaymentImplementation {
  LocalPaymentService(super.ref);
  bool _allowed(String company, String permission) {
    try {
      final session = ref.read(sessionProvider).asData?.value;
      final db = ref.read(localDatabaseProvider).asData?.value;
      if (session == null ||
          db == null ||
          db.isClosed ||
          session.isGuest ||
          !session.isActive ||
          session.mustChangePassword ||
          ref.read(selectedCompanyProvider) != company) {
        return false;
      }
      final saved = session.isLocalOnly
          ? LocalEntityStore(db).get('session_user', session.id)
          : null;
      if (session.isLocalOnly && saved == null) return false;
      final actor = saved == null ? session : SessionUser.fromJson(saved);
      return actor.isActive &&
          !actor.mustChangePassword &&
          actor.hasPermissionFor(company, permission);
    } catch (_) {
      return false;
    }
  }

  Future<T> _work<T>(
    String company,
    String permission,
    Future<T> Function() action,
  ) => runRepositoryWork(
    ref,
    action,
    isAllowed: () => _allowed(company, permission),
  );
  @override
  Future<List<Map<String, dynamic>>> methods(
    String company, {
    bool admin = false,
  }) => _work(
    company,
    admin ? 'companies:manage' : 'catalog:read',
    () => super.methods(company, admin: admin),
  );
  @override
  Future<void> createMethod(String company, Map<String, dynamic> input) =>
      _work(
        company,
        'companies:manage',
        () => super.createMethod(company, Map.of(input)),
      );
  @override
  Future<void> setActive(String company, String id, bool active) => _work(
    company,
    'companies:manage',
    () => super.setActive(company, id, active),
  );
  @override
  Future<List<Map<String, dynamic>>> proofs(
    String company, {
    String? orderId,
    bool pending = false,
  }) => _work(
    company,
    pending ? 'payments:write' : 'catalog:read',
    () => super.proofs(company, orderId: orderId, pending: pending),
  );
  @override
  Future<Map<String, dynamic>> submit(
    String company,
    String orderId,
    String methodId,
    String reference, {
    int? amountMinor,
    String senderAccount = '',
    String attachment = '',
  }) => _work(
    company,
    'catalog:read',
    () => super.submit(
      company,
      orderId,
      methodId,
      reference,
      amountMinor: amountMinor,
      senderAccount: senderAccount,
      attachment: attachment,
    ),
  );
  @override
  Future<void> review(
    String company,
    String id,
    String decision,
    String? reason, {
    bool verifiedReceived = false,
    String receivedReference = '',
  }) => _work(
    company,
    'payments:write',
    () => super.review(
      company,
      id,
      decision,
      reason,
      verifiedReceived: verifiedReceived,
      receivedReference: receivedReference,
    ),
  );
}
