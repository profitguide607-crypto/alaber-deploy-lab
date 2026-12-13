/// One atomic local envelope contains encrypted data, audit and receipt/pending
/// intent. Implementations must CAS on the exact previous envelope and never
/// open the accounting/chat databases. No schema or migration is introduced.
abstract interface class WitnessDurableStore {
  Future<Map<String, dynamic>?> read();
  Future<void> compareAndSwap(String expected, Map<String, dynamic> next);
}
