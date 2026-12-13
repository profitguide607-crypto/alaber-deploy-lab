import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/networking/api_client.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';

class PaymentIntentDraft {
  const PaymentIntentDraft({
    required this.id,
    required this.nonce,
    required this.amountMinor,
    required this.currency,
    required this.status,
  });
  final String id, nonce, currency, status;
  final int amountMinor;
  factory PaymentIntentDraft.fromJson(Map<String, dynamic> row) {
    final amount = row['amountMinor'] ?? row['amount_minor'];
    if (row['id'] is! String ||
        (row['id'] as String).isEmpty ||
        row['nonce'] is! String ||
        (row['nonce'] as String).length < 16 ||
        amount is! int ||
        amount <= 0 ||
        amount > 9007199254740991 ||
        !RegExp(r'^[A-Z]{3}$').hasMatch('${row['currency']}') ||
        ![
          'awaiting_user_action',
          'returned',
          'pending_provider',
        ].contains(row['status'])) {
      throw const FormatException('payment_intent_response_invalid');
    }
    return PaymentIntentDraft(
      id: row['id'],
      nonce: row['nonce'],
      amountMinor: amount,
      currency: row['currency'],
      status: row['status'],
    );
  }
}

class PaymentIntentsRepository {
  PaymentIntentsRepository(this.ref);
  final Ref ref;
  bool _allowed(String company) {
    final actor = ref.read(sessionProvider).asData?.value;
    final db = ref.read(localDatabaseProvider).asData?.value;
    return actor != null &&
        actor.isActive &&
        !actor.isGuest &&
        !actor.isLocalOnly &&
        !actor.mustChangePassword &&
        ref.read(selectedCompanyProvider) == company &&
        ref.read(networkSettingsProvider).allowsNetwork &&
        db != null &&
        !db.isClosed &&
        !db.isMaintenanceActive &&
        !db.requiresRestoreReview;
  }

  Future<T> _work<T>(
    String company,
    Future<T> Function(Dio dio) action,
  ) => runRepositoryWork(ref, () async {
    final dio = ref.read(dioProvider),
        base = requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl);
    final result = await action(dio);
    if (base != requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl)) {
      throw StateError('payment_api_destination_changed');
    }
    return result;
  }, isAllowed: () => _allowed(company));
  Options get _options => Options(followRedirects: false, maxRedirects: 0);
  Future<PaymentIntentDraft> create({
    required String companyId,
    required String invoiceId,
    required String methodId,
  }) => _work(companyId, (dio) async {
    final r = await dio.post<Map<String, dynamic>>(
      '/companies/${Uri.encodeComponent(companyId)}/payment-intents',
      data: {'invoiceId': invoiceId, 'methodId': methodId},
      options: _options,
    );
    final row = r.data;
    if (row == null ||
        row['companyId'] != companyId ||
        row['invoiceId'] != invoiceId ||
        row['methodId'] != methodId) {
      throw const FormatException('payment_intent_scope_mismatch');
    }
    return PaymentIntentDraft.fromJson(row);
  });
  Future<void> createAttempt({
    required String invoiceId,
    required String companyId,
    required String intentId,
    required String packageName,
  }) => _work(companyId, (dio) async {
    final store = LocalEntityStore(
      await ref.read(localDatabaseProvider.future),
    );
    final actor = ref.read(sessionProvider).asData!.value!.id;
    final launchId = '$companyId:$actor:$intentId';
    store.database.transaction(() {
      if (store.get('payment_app_launch', launchId) != null) {
        throw StateError('payment_launch_requires_independent_reconciliation');
      }
      if (store.database.hasOutstandingSyncOperation(
        'payment_app_launch',
        launchId,
      )) {
        throw StateError('payment_launch_dirty_row');
      }
      final row = {
        'id': launchId,
        'company_id': companyId,
        'actor_id': actor,
        'intent_id': intentId,
        'invoice_id': invoiceId,
        'package_name': packageName.trim(),
        'api_destination': requireValidApiBaseUrl(dio.options.baseUrl),
        'status': 'awaiting_independent_reconciliation',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      };
      store.put(type: 'payment_app_launch', id: launchId, payload: row);
      if (store.get('payment_app_launch', launchId)?['status'] !=
          'awaiting_independent_reconciliation') {
        throw StateError('payment_launch_not_persisted');
      }
    });
    final r = await dio.post<Map<String, dynamic>>(
      '/companies/${Uri.encodeComponent(companyId)}/payment-intents/${Uri.encodeComponent(intentId)}/attempts',
      data: {'packageName': packageName},
      options: _options,
    );
    final row = r.data;
    if (row == null ||
        row['intentId'] != intentId ||
        row['packageName'] != packageName.trim() ||
        row['status'] != 'awaiting_user_action' ||
        row['id'] is! String) {
      throw const FormatException('payment_attempt_scope_mismatch');
    }
  });
  List<Map<String, dynamic>> pendingLaunches(String company, String invoice) {
    if (!_allowed(company)) return [];
    final db = ref.read(localDatabaseProvider).asData?.value;
    final actor = ref.read(sessionProvider).asData?.value?.id;
    return db == null
        ? []
        : LocalEntityStore(db)
              .list('payment_app_launch')
              .where(
                (r) =>
                    r['company_id'] == company &&
                    r['actor_id'] == actor &&
                    r['invoice_id'] == invoice &&
                    r['status'] == 'awaiting_independent_reconciliation',
              )
              .toList();
  }

  Future<void> returned({
    required String companyId,
    required String intentId,
  }) => _work(companyId, (dio) async {
    final r = await dio.post<Map<String, dynamic>>(
      '/companies/${Uri.encodeComponent(companyId)}/payment-intents/${Uri.encodeComponent(intentId)}/returned',
      options: _options,
    );
    final row = r.data;
    if (row == null ||
        row['id'] != intentId ||
        ![
          'awaiting_user_action',
          'returned',
          'pending_provider',
          'succeeded',
          'failed',
          'expired',
          'cancelled',
        ].contains(row['status'])) {
      throw const FormatException('payment_return_scope_mismatch');
    }
  });
}

final paymentIntentsRepositoryProvider = Provider<PaymentIntentsRepository>(
  PaymentIntentsRepository.new,
);
