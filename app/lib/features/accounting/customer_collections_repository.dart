import 'dart:async';

import '../reports/local_financial_reports.dart';
import '../orders/local_order_workflow.dart';
import '../../core/routing/app_preferences.dart';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/offline_repository_support.dart';
import '../../core/session/session_providers.dart';

class OpenSalesInvoice {
  const OpenSalesInvoice({
    required this.id,
    required this.invoiceNumber,
    required this.orderNumber,
    required this.customerName,
    required this.currency,
    required this.totalMinor,
    required this.paidMinor,
    required this.outstandingMinor,
    required this.issuedAt,
    required this.localPendingReceipt,
  });

  final String id;
  final String invoiceNumber;
  final String orderNumber;
  final String customerName;
  final String currency;
  final String issuedAt;
  final int totalMinor;
  final int paidMinor;
  final int outstandingMinor;
  final bool localPendingReceipt;

  factory OpenSalesInvoice.fromJson(Map<String, dynamic> json) =>
      OpenSalesInvoice(
        id: json['id'].toString(),
        invoiceNumber: (json['invoice_number'] ?? '').toString(),
        orderNumber: (json['order_number'] ?? '').toString(),
        customerName: (json['customer_name'] ?? '').toString(),
        currency: (json['currency'] ?? '').toString(),
        totalMinor: (json['total_minor'] as num?)?.toInt() ?? 0,
        paidMinor: (json['paid_minor'] as num?)?.toInt() ?? 0,
        outstandingMinor: (json['outstanding_minor'] as num?)?.toInt() ?? 0,
        issuedAt: (json['issued_at'] ?? '').toString(),
        localPendingReceipt: json['local_pending_receipt'] == true,
      );
}

class CustomerCollectionsRepository {
  CustomerCollectionsRepository(this._ref);

  final Ref _ref;

  Future<OfflineRepositorySupport> get _local async =>
      OfflineRepositorySupport(await _ref.read(localDatabaseProvider.future));

  bool _offline(DioException error) =>
      error.response == null || (error.response?.statusCode ?? 0) >= 500;

  Future<List<OpenSalesInvoice>> invoices(
    String companyId,
    String query,
  ) async {
    final reports = _ref.read(localFinancialReportsProvider);
    if (await reports.isLocal(companyId)) {
      await reports.authorize(companyId, permission: 'payments:write');
      return _filter(
        (await _local).store
            .list('local_sales_invoice')
            .where((r) => r['company_id'] == companyId)
            .map(
              (r) => {
                ...r,
                'id': r['order_id'],
                'outstanding_minor': r['balance_minor'],
                'issued_at': r['created_at'],
              },
            ),
        query,
      );
    }
    final local = await _local;
    final cached = local.store
        .list('open_invoice')
        .where((row) => row['_company'] == companyId)
        .toList();
    if (cached.isNotEmpty) {
      unawaited(
        _refreshInvoices(
          companyId,
          query,
        ).catchError((_) => const <OpenSalesInvoice>[]),
      );
      return _filter(cached, query);
    }
    try {
      return await _refreshInvoices(companyId, query);
    } on DioException catch (error) {
      if (!_offline(error)) rethrow;
      return const [];
    }
  }

  Future<List<OpenSalesInvoice>> _refreshInvoices(
    String companyId,
    String query,
  ) async {
    final rows =
        ((await _ref
                        .read(dioProvider)
                        .get<List<dynamic>>(
                          '/companies/$companyId/invoices',
                          queryParameters: {'q': query, 'limit': 100},
                        ))
                    .data ??
                const [])
            .whereType<Map>()
            .map((row) => row.cast<String, dynamic>())
            .toList();
    final local = await _local;
    for (final row in rows) {
      local.store.put(
        type: 'open_invoice',
        id: '$companyId:${row['id']}',
        payload: {...row, '_company': companyId},
      );
    }
    return rows.map(OpenSalesInvoice.fromJson).toList();
  }

  List<OpenSalesInvoice> _filter(
    Iterable<Map<String, dynamic>> rows,
    String query,
  ) => rows
      .where(
        (row) =>
            row['status'] != 'paid' &&
            ((row['outstanding_minor'] as num?)?.toInt() ?? 0) > 0,
      )
      .where(
        (row) =>
            query.trim().isEmpty ||
            row.toString().toLowerCase().contains(query.toLowerCase()),
      )
      .map(OpenSalesInvoice.fromJson)
      .toList();

  Future<Map<String, dynamic>> recordReceipt({
    required String companyId,
    required String invoiceId,
    required int amountMinor,
    required String method,
    required String idempotencyKey,
    String? bankAccountId,
  }) async {
    if (await _ref.read(localFinancialReportsProvider).isLocal(companyId)) {
      if (_ref.read(selectedCompanyProvider) != companyId) {
        throw StateError('company_selection_mismatch');
      }
      if (!{'cash', 'bank', 'bank_transfer'}.contains(method)) {
        throw StateError('payment_destination_invalid');
      }
      return _ref
          .read(localOrderWorkflowProvider)
          .collect(
            id: invoiceId,
            amount: amountMinor,
            destinationType: method == 'cash' ? 'cash' : 'bank_account',
            destinationId: bankAccountId ?? '',
            operationId: idempotencyKey,
          );
    }
    final data = {
      'invoiceId': invoiceId,
      'amountMinor': amountMinor,
      'method': method,
      'bankAccountId': ?bankAccountId,
    };
    final local = await _local;
    final operationId = idempotencyKey;
    final localId = '$companyId:$idempotencyKey';
    local.pending(
      type: 'payment_receipt',
      id: localId,
      operation: 'record-receipt',
      payload: {
        ...data,
        'companyId': companyId,
        'invoiceId': invoiceId,
        'idempotencyKey': idempotencyKey,
        'local_pending': true,
      },
      operationId: operationId,
    );
    _markInvoiceReceiptPending(local, companyId, invoiceId);

    try {
      final result =
          (await _ref
                  .read(dioProvider)
                  .post<Map<String, dynamic>>(
                    '/companies/$companyId/receipts',
                    data: data,
                    options: Options(
                      headers: {'Idempotency-Key': idempotencyKey},
                    ),
                  ))
              .data ??
          <String, dynamic>{};
      local.database.markSyncResult(operationId, status: 'applied');
      _applyConfirmedReceipt(
        local,
        companyId,
        invoiceId,
        (result['amount_minor'] as num?)?.toInt() ?? amountMinor,
        idempotencyKey,
      );
      return {...result, 'local_pending': false, 'receipt_recorded': true};
    } on DioException catch (error) {
      if (!_offline(error)) {
        local.database.markSyncResult(
          operationId,
          status: 'dead_letter',
          error: error.message,
        );
        _markInvoiceReceiptFailed(local, companyId, invoiceId);
        rethrow;
      }
      final queued = local.store.get('payment_receipt', localId) ?? {};
      return {...queued, 'local_pending': true, 'receipt_recorded': false};
    }
  }

  void _markInvoiceReceiptPending(
    OfflineRepositorySupport local,
    String companyId,
    String invoiceId,
  ) {
    final id = '$companyId:$invoiceId';
    final current = local.store.get('open_invoice', id);
    if (current == null) return;
    local.store.put(
      type: 'open_invoice',
      id: id,
      payload: {
        ...current,
        'local_pending_receipt': true,
        'local_receipt_status': 'pending',
      },
    );
  }

  void _applyConfirmedReceipt(
    OfflineRepositorySupport local,
    String companyId,
    String invoiceId,
    int amountMinor,
    String idempotencyKey,
  ) {
    final id = '$companyId:$invoiceId';
    final current = local.store.get('open_invoice', id);
    if (current == null) return;
    final confirmedKeys =
        (current['local_confirmed_receipt_keys'] as List? ?? const [])
            .map((key) => key.toString())
            .toList();
    var paid = (current['paid_minor'] as num?)?.toInt() ?? 0;
    if (!confirmedKeys.contains(idempotencyKey)) {
      paid += amountMinor;
      confirmedKeys.add(idempotencyKey);
    }
    final total = (current['total_minor'] as num?)?.toInt() ?? paid;
    if (paid > total) paid = total;
    final outstanding = total - paid;
    local.store.put(
      type: 'open_invoice',
      id: id,
      payload: {
        ...current,
        'paid_minor': paid,
        'outstanding_minor': outstanding,
        'status': outstanding == 0 ? 'paid' : 'partially_paid',
        'local_pending_receipt': false,
        'local_receipt_status': 'confirmed',
        'local_confirmed_receipt_keys': confirmedKeys,
      },
    );
  }

  void _markInvoiceReceiptFailed(
    OfflineRepositorySupport local,
    String companyId,
    String invoiceId,
  ) {
    final id = '$companyId:$invoiceId';
    final current = local.store.get('open_invoice', id);
    if (current == null) return;
    local.store.put(
      type: 'open_invoice',
      id: id,
      payload: {
        ...current,
        'local_pending_receipt': false,
        'local_receipt_status': 'failed',
      },
    );
  }
}

final customerCollectionsRepositoryProvider =
    Provider<CustomerCollectionsRepository>(
      (ref) => CustomerCollectionsRepository(ref),
    );

typedef OpenInvoicesQuery = ({String companyId, String query});

final openInvoicesProvider =
    FutureProvider.family<List<OpenSalesInvoice>, OpenInvoicesQuery>(
      (ref, query) => ref
          .watch(customerCollectionsRepositoryProvider)
          .invoices(query.companyId, query.query),
    );
