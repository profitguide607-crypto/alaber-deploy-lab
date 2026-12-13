/// Independent, read-only contracts. No database, networking or financial writes.
class AssistantScope {
  AssistantScope({
    required this.user,
    required this.company,
    required this.warehouse,
    required Set<String> permissions,
    this.active = true,
    this.mustChangePassword = false,
    this.guest = false,
    this.currency,
    this.period,
  }) : permissions = Set<String>.unmodifiable(permissions);
  final String user, company;
  final String? warehouse, currency, period;
  final Set<String> permissions;
  final bool active, mustChangePassword, guest;
  bool get usable =>
      active && !mustChangePassword && user.isNotEmpty && company.isNotEmpty;
  String get identity => '$user\u0000$company\u0000${warehouse ?? ""}';
}

enum AssistantRecordKind { guide, faq, product, report, personal }

class AssistantRecord {
  const AssistantRecord({
    required this.id,
    required this.company,
    required this.kind,
    required this.title,
    required this.text,
    this.warehouse,
    this.user,
    this.currency,
    this.period,
    this.approved = false,
    this.published = false,
  });
  final String id, company, title, text;
  final String? warehouse, user, currency, period;
  final AssistantRecordKind kind;
  final bool approved, published;
}

class AssistantAnswer {
  const AssistantAnswer(
    this.text,
    this.sources, {
    this.refused = false,
    this.private = false,
  });
  final String text;
  final List<String> sources;
  final bool refused;

  /// Personal answers must never become shared FAQ suggestions.
  final bool private;
}

/// Adapters must enforce current app authorization as well as returning scoped
/// projections. The engine independently verifies every record after awaits.
abstract interface class AssistantReadPort {
  Future<List<AssistantRecord>> search(
    AssistantScope scope,
    String query,
    int limit,
  );
}

typedef AssistantScopeGuard = bool Function(AssistantScope scope);
