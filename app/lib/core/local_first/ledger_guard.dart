/// Double-entry validation performed on the device before a write is queued.
///
/// The server validates too. This exists because an unbalanced entry that reaches
/// the outbox will be rejected there, retried five times, and then become a dead
/// letter — the operator sees "sync failed" instead of "this entry doesn't
/// balance". Catching it at the point of entry is the difference between a
/// usable product and a support ticket.
library;

class LedgerLine {
  const LedgerLine({
    required this.accountId,
    required this.debitMinor,
    required this.creditMinor,
  });

  final String accountId;
  final int debitMinor;
  final int creditMinor;

  bool get isDebit => debitMinor > 0;
  bool get isEmpty => debitMinor == 0 && creditMinor == 0;

  /// Movement on the normal balance: debit is positive, credit is negative.
  int get signedAmount => debitMinor - creditMinor;
}

enum LedgerProblem {
  noLines,
  lineWithNoDirection,
  lineWithBothDirections,
  negativeAmount,
  unbalanced,
  singleAccountOnly,
  duplicateAccountOnSameSide,
}

class LedgerViolation {
  const LedgerViolation(this.problem, this.detail);

  final LedgerProblem problem;
  final String detail;

  @override
  String toString() => '${problem.name}: $detail';
}

class LedgerCheck {
  const LedgerCheck({
    required this.debitTotalMinor,
    required this.creditTotalMinor,
    required this.violations,
  });

  final int debitTotalMinor;
  final int creditTotalMinor;
  final List<LedgerViolation> violations;

  bool get isBalanced =>
      violations.isEmpty && debitTotalMinor == creditTotalMinor;

  int get differenceMinor => debitTotalMinor - creditTotalMinor;

  @override
  String toString() =>
      'LedgerCheck(debit: $debitTotalMinor, credit: $creditTotalMinor, '
      'balanced: $isBalanced, violations: ${violations.map((v) => v.problem.name).toList()})';
}

/// Validates a set of lines as one entry.
///
/// Rejecting an entry whose only line is a debit against the same account is not
/// pedantry: it nets to zero but corrupts every per-account movement report, and
/// it is how a "fix" for a failed post gets made at 2am.
class LedgerGuard {
  const LedgerGuard._();

  static LedgerCheck check(List<LedgerLine> lines) {
    final violations = <LedgerViolation>[];
    var debit = 0;
    var credit = 0;

    if (lines.isEmpty) {
      violations.add(
        const LedgerViolation(LedgerProblem.noLines, 'an entry needs at least two lines'),
      );
      return const LedgerCheck(
        debitTotalMinor: 0,
        creditTotalMinor: 0,
        violations: [
          LedgerViolation(LedgerProblem.noLines, 'an entry needs at least two lines'),
        ],
      );
    }

    final accountsPerSide = <String>{};
    for (final line in lines) {
      if (line.debitMinor < 0 || line.creditMinor < 0) {
        violations.add(
          LedgerViolation(
            LedgerProblem.negativeAmount,
            'account ${line.accountId} has a negative amount',
          ),
        );
      }
      if (line.isEmpty) {
        violations.add(
          LedgerViolation(
            LedgerProblem.lineWithNoDirection,
            'account ${line.accountId} has neither debit nor credit',
          ),
        );
        continue;
      }
      if (line.debitMinor > 0 && line.creditMinor > 0) {
        violations.add(
          LedgerViolation(
            LedgerProblem.lineWithBothDirections,
            'account ${line.accountId} is debited and credited on the same line',
          ),
        );
      }
      debit += line.debitMinor;
      credit += line.creditMinor;
      final side = line.isDebit ? 'D' : 'C';
      if (!accountsPerSide.add('${line.accountId}:$side')) {
        violations.add(
          LedgerViolation(
            LedgerProblem.duplicateAccountOnSameSide,
            'account ${line.accountId} appears twice on side $side',
          ),
        );
      }
    }

    if (lines.length == 1) {
      violations.add(
        const LedgerViolation(
          LedgerProblem.singleAccountOnly,
          'a single line cannot balance against anything',
        ),
      );
    }
    if (debit != credit) {
      violations.add(
        LedgerViolation(
          LedgerProblem.unbalanced,
          'debits $debit != credits $credit (difference ${debit - credit})',
        ),
      );
    }

    return LedgerCheck(
      debitTotalMinor: debit,
      creditTotalMinor: credit,
      violations: violations,
    );
  }

  /// Convenience for callers that want a boolean and a reason.
  static LedgerCheck require(List<LedgerLine> lines) {
    final result = check(lines);
    if (!result.isBalanced) {
      throw LedgerRejected(result);
    }
    return result;
  }
}

class LedgerRejected implements Exception {
  const LedgerRejected(this.check);

  final LedgerCheck check;

  @override
  String toString() => 'LedgerRejected(${check.violations.join('; ')})';
}
