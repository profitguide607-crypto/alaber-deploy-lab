import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import '../catalog/engine/catalog_stock.dart';
import 'fiscal_close_plan.dart';
import 'local_fiscal_review.dart';
import 'payment_destination_store.dart' show paymentCurrencyCodes;

/// Actual local-only atomic close/open for an ended, reconciled year. Foreign
/// positions and missing rollforward evidence remain blockers, never bypassed.
class LocalFiscalClose {
  LocalFiscalClose(this.ref);
  final Ref ref;
  bool allowed(String company) {
    final db = ref.read(localDatabaseProvider).asData?.value;
    final session = ref.read(sessionProvider).asData?.value;
    if (db == null ||
        db.isClosed ||
        session == null ||
        ref.read(selectedCompanyProvider) != company) {
      return false;
    }
    final saved = LocalEntityStore(db).get('session_user', session.id);
    final actor = saved == null ? null : SessionUser.fromJson(saved);
    return actor?.isLocalOnly == true &&
        actor?.isActive == true &&
        actor?.isGuest == false &&
        actor?.mustChangePassword == false &&
        actor!.hasPermissionFor(company, 'accounting:write') &&
        actor.hasPermissionFor(company, 'companies:manage');
  }

  Future<Map<String, dynamic>> close({
    required String company,
    required int year,
    required String retainedAccountId,
    required String reviewedSource,
    required String reviewedConfiguration,
  }) => runRepositoryWork(ref, () async {
    final db = await ref.read(localDatabaseProvider.future);
    if (!allowed(company)) throw StateError('permission_denied');
    final store = LocalEntityStore(db);
    final actor = ref.read(sessionProvider).asData!.value!.id;
    return db.transaction(() {
      if (!allowed(company)) throw StateError('permission_denied');
      final id = '$company:$year';
      final old = store.get('local_fiscal_close', id);
      if (old != null) {
        if (old['source_fingerprint'] != reviewedSource ||
            old['configuration_fingerprint'] != reviewedConfiguration ||
            old['retained_account_id'] != retainedAccountId) {
          throw StateError('fiscal_close_idempotency_conflict');
        }
        return old;
      }
      final policy = store.get('company_accounting_policy', company);
      final anchor = LocalFiscalReview.date(
        '${policy?['fiscal_starts_on'] ?? ''}',
      );
      if (year < anchor.year) {
        throw StateError('fiscal_close_before_policy_anchor');
      }
      final review = LocalFiscalReview(store).review(company, year);
      if (review['source_fingerprint'] != reviewedSource ||
          review['configuration_fingerprint'] != reviewedConfiguration) {
        throw StateError('fiscal_close_review_changed');
      }
      final next = LocalFiscalReview.date('${review['next_starts_on']}');
      if (DateTime.now().toUtc().isBefore(next)) {
        throw StateError('fiscal_year_not_ended');
      }
      if (year > anchor.year &&
          store.get('local_fiscal_close', '$company:${year - 1}') == null) {
        throw StateError('fiscal_close_previous_year_required');
      }
      final retained = store.get('ledger_account', retainedAccountId);
      if (retained == null ||
          retained['_company'] != company ||
          retained['account_type'] != 'equity' ||
          !paymentCurrencyCodes(
            retained['currencies'] ??
                retained['supported_currencies'] ??
                retained['currency'],
          ).contains(review['currency']) ||
          ![true, 1].contains(retained['is_posting']) ||
          ![true, 1].contains(retained['is_active'])) {
        throw StateError('retained_earnings_account_required');
      }
      final overlaps = review['overlapping_periods'] as List;
      if (overlaps.any(
        (p) =>
            p['status'] == 'closed' ||
            '${p['starts_on'] ?? p['startsOn']}'.compareTo(
                  '${review['starts_on']}',
                ) <
                0 ||
            '${p['ends_on'] ?? p['endsOn']}'.compareTo('${review['ends_on']}') >
                0,
      )) {
        throw StateError('fiscal_close_period_requires_review');
      }
      final nextDates = LocalFiscalReview.range(
        '${policy!['fiscal_starts_on']}',
        year + 1,
      );
      for (final type in ['fiscal_period', 'local_fiscal_period']) {
        for (final period in store.list(type)) {
          if ((period['company_id'] ?? period['_company']) != company) continue;
          final from = '${period['starts_on'] ?? period['startsOn']}';
          final to = '${period['ends_on'] ?? period['endsOn']}';
          LocalFiscalReview.date(from);
          LocalFiscalReview.date(to);
          if (from.compareTo(nextDates[1]) <= 0 &&
              to.compareTo(nextDates[0]) >= 0) {
            throw StateError('next_fiscal_period_already_exists');
          }
        }
      }
      final plan = FiscalClosePlan.build(review, '${retained['code']}');
      final now = DateTime.now().toUtc().toIso8601String();
      final journalId = 'fiscal-close:$id';
      final lines = plan['closing_lines'] as List;
      if (lines.isNotEmpty) {
        if (store.get(StockBook.journalType, journalId) != null) {
          throw StateError('fiscal_close_orphan_journal_requires_review');
        }
        store.put(
          type: StockBook.journalType,
          id: journalId,
          payload: {
            'id': journalId,
            'company_id': company,
            'currency': review['currency'],
            'booked_at': '${review['ends_on']}T23:59:59Z',
            'memo': 'إقفال نتيجة السنة $year',
            'source': 'annual_close',
            'fiscal_year': year,
            'lines': lines,
            'total_debit': plan['total_debit'],
            'total_credit': plan['total_credit'],
            'immutable': true,
            'status': 'posted',
            'actor_id': actor,
            'source_fingerprint': reviewedSource,
          },
        );
      }
      store.put(
        type: 'local_fiscal_period',
        id: 'closed:$id',
        payload: {
          'id': 'closed:$id',
          'company_id': company,
          'starts_on': review['starts_on'],
          'ends_on': review['ends_on'],
          'status': 'closed',
          'close_id': id,
          'closed_at': now,
        },
      );
      final opening = {
        'id': id,
        'company_id': company,
        'currency': review['currency'],
        'starts_on': nextDates[0],
        'ends_on': nextDates[1],
        'status': 'posted',
        'immutable': true,
        'balances': plan['opening_balances'],
        'source_close_id': id,
        'not_reposted_to_continuous_ledger': true,
        'created_by': actor,
        'created_at': now,
      };
      store.put(type: 'local_fiscal_opening', id: id, payload: opening);
      store.put(
        type: 'local_fiscal_period',
        id: 'open:$company:${year + 1}',
        payload: {
          'id': 'open:$company:${year + 1}',
          'company_id': company,
          'starts_on': nextDates[0],
          'ends_on': nextDates[1],
          'status': 'open',
          'source_close_id': id,
        },
      );
      final receipt = <String, dynamic>{
        'id': id,
        'company_id': company,
        'year': year,
        'currency': review['currency'],
        'source_fingerprint': reviewedSource,
        'configuration_fingerprint': reviewedConfiguration,
        'retained_account_id': retainedAccountId,
        'journal_id': lines.isEmpty ? null : journalId,
        'opening_id': id,
        'net_income_minor': plan['net_income_minor'],
        'closed_by': actor,
        'closed_at': now,
        'immutable': true,
        'FX_rollforward_accepted': false,
        'production_acceptance': false,
      };
      store.put(type: 'local_fiscal_close', id: id, payload: receipt);
      store.put(
        type: 'audit_event',
        id: 'fiscal-close:$id',
        payload: {...receipt, 'action': 'fiscal_close_open'},
      );
      return receipt;
    });
  }, isAllowed: () => allowed(company));
}

final localFiscalCloseProvider = Provider(LocalFiscalClose.new);
