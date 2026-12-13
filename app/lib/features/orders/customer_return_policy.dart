const customerReturnPolicyVersion = 'customer-intake-v1';
const customerReturnWindowHours = 24;
Map<String, dynamic> customerReturnSnapshot(DateTime receivedAt) => {
  'version': customerReturnPolicyVersion,
  'hours': customerReturnWindowHours,
  'received_at': receivedAt.toUtc().toIso8601String(),
  'deadline_at': receivedAt
      .toUtc()
      .add(const Duration(hours: customerReturnWindowHours))
      .toIso8601String(),
};
({bool allowed, bool manualReview}) customerReturnWindow(
  Map<String, dynamic>? snapshot,
  DateTime now,
) {
  if (snapshot == null) return (allowed: true, manualReview: true);
  final start = DateTime.tryParse('${snapshot['received_at']}');
  final end = DateTime.tryParse('${snapshot['deadline_at']}');
  return (
    allowed:
        snapshot['version'] == customerReturnPolicyVersion &&
        start != null &&
        end != null &&
        !end.isBefore(start) &&
        !now.isBefore(start) &&
        !now.isAfter(end),
    manualReview: false,
  );
}
