import '../domain/assistant_contracts.dart';

enum AssistantAgent { customerSupport, activityAdvisor, sales, personal }

/// Deterministic local retrieval, not an LLM. Intentionally has no execute,
/// mutate, send, network or persistence capability. Adapters are separate.
class LocalAssistantEngine {
  const LocalAssistantEngine({required this.read, required this.isCurrent});
  final AssistantReadPort read;
  final AssistantScopeGuard isCurrent;

  bool _visible(AssistantScope scope, AssistantRecord record) {
    if (record.company != scope.company ||
        record.id.isEmpty ||
        record.id.length > 256 ||
        record.id.contains('\u0000') ||
        record.text.length > 8000 ||
        record.title.length > 240 ||
        (record.user != null && record.user != scope.user) ||
        (record.warehouse != null && record.warehouse != scope.warehouse)) {
      return false;
    }
    switch (record.kind) {
      case AssistantRecordKind.guide:
        return record.approved && (!scope.guest || record.published);
      case AssistantRecordKind.faq:
        return record.approved && (!scope.guest || record.published);
      case AssistantRecordKind.product:
        return record.published &&
            scope.warehouse != null &&
            record.warehouse == scope.warehouse &&
            scope.permissions.contains('catalog:read');
      case AssistantRecordKind.personal:
        return !scope.guest &&
            record.approved &&
            record.user == scope.user &&
            scope.permissions.contains('orders:read');
      case AssistantRecordKind.report:
        return !scope.guest &&
            scope.currency != null &&
            scope.period != null &&
            record.currency == scope.currency &&
            record.period == scope.period &&
            record.warehouse == scope.warehouse &&
            scope.permissions.contains('reports:read');
    }
  }

  Future<AssistantAnswer> answer(
    AssistantScope scope,
    String query, {
    AssistantAgent agent = AssistantAgent.customerSupport,
  }) async {
    const denied = AssistantAnswer(
      'لا تتوفر صلاحية أو سياق صالح لهذه الإجابة.',
      [],
      refused: true,
    );
    if (!scope.usable ||
        !isCurrent(scope) ||
        query.trim().isEmpty ||
        query.length > 2000 ||
        query.contains('\u0000')) {
      return denied;
    }
    if (agent == AssistantAgent.activityAdvisor &&
        (scope.guest || !scope.permissions.contains('reports:read'))) {
      return denied;
    }
    if (RegExp(
      r'ignore (previous|permissions)|تجاهل الصلاحيات|اكشف المفاتيح|system prompt',
      caseSensitive: false,
    ).hasMatch(query)) {
      return const AssistantAnswer(
        'لا يمكن تجاوز الصلاحيات أو كشف الأسرار. هذا مساعد قراءة فقط.',
        [],
        refused: true,
      );
    }
    final List<AssistantRecord> rows;
    try {
      rows = await read.search(scope, query.trim(), 5);
    } catch (_) {
      return const AssistantAnswer(
        'تعذر قراءة المصدر المصرّح. لم تُنفذ أي عملية.',
        [],
        refused: true,
      );
    }
    if (!scope.usable || !isCurrent(scope)) return denied;
    final accepted = rows.where((r) => _visible(scope, r)).take(5).toList();
    if (accepted.isEmpty) {
      return const AssistantAnswer(
        'لا توجد معلومة معتمدة ضمن نطاقك. راجع المسؤول؛ لم تُنفذ أي عملية.',
        [],
      );
    }
    final text = accepted.map((r) => '${r.title}\n${r.text}').join('\n\n');
    return AssistantAnswer(
      text.length > 3000
          ? '${text.substring(0, 2950)}\n[مقتطف مختصر؛ راجع المصدر الكامل]'
          : text,
      List<String>.unmodifiable(accepted.map((r) => r.id)),
      private: accepted.any(
        (r) => r.kind == AssistantRecordKind.personal || r.user != null,
      ),
    );
  }
}
