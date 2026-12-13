import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/image_reference_field.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';

/// Shared validation/storage for the existing bank_account and wallet_account
/// records. No duplicated accounts, names or provider-specific UI constants.
class PaymentDestinationStore {
  PaymentDestinationStore(this.ref);
  final Ref ref;
  Future<LocalEntityStore> get store async =>
      LocalEntityStore(await ref.read(localDatabaseProvider.future));

  Future<bool> isLocal(String company) async {
    final row = (await store).get('company', company);
    return row?['local_only'] == true || row?['local_only'] == 1;
  }

  bool mayManageNow(String company) {
    try {
      final session = ref.read(sessionProvider).asData?.value;
      final db = ref.read(localDatabaseProvider).asData?.value;
      if (session == null || db == null || db.isClosed) return false;
      final saved = session.isLocalOnly
          ? LocalEntityStore(db).get('session_user', session.id)
          : null;
      if (session.isLocalOnly && saved == null) return false;
      final actor = saved == null ? session : SessionUser.fromJson(saved);
      return actor.isActive &&
          !actor.isGuest &&
          !actor.mustChangePassword &&
          actor.hasPermissionFor(company, 'companies:manage');
    } catch (_) {
      return false;
    }
  }

  Future<void> authorize(String company, {bool write = false}) async {
    var user = ref.read(sessionProvider).asData?.value;
    if (user != null && user.isLocalOnly && !user.isGuest) {
      final saved = (await store).get('session_user', user.id);
      user = saved == null ? null : SessionUser.fromJson(saved);
    }
    if (user == null ||
        !user.isActive ||
        user.mustChangePassword ||
        user.isGuest ||
        !user.hasPermissionFor(
          company,
          write ? 'companies:manage' : 'accounting:read',
        )) {
      throw StateError('permission_denied');
    }
  }

  Future<List<Map<String, dynamic>>> accounts(String company) async =>
      (await store)
          .list('ledger_account')
          .where(
            (r) =>
                r['_company'] == company &&
                (r['is_posting'] == true || r['is_posting'] == 1) &&
                (r['is_active'] == true || r['is_active'] == 1) &&
                r['account_type'] == 'asset',
          )
          .toList();

  Future<Map<String, dynamic>> validate(
    String company,
    Map<String, dynamic> input,
  ) async {
    await authorize(company, write: true);
    final ledgerId =
        (input['ledgerAccountId'] ?? input['ledger_account_id'])?.toString() ??
        '';
    final matches = (await store)
        .list('ledger_account')
        .where(
          (r) =>
              (r['id'] == ledgerId || '$company:${r['id']}' == ledgerId) &&
              r['_company'] == company,
        )
        .toList();
    final ledger = matches.length == 1 ? matches.single : null;
    if (ledgerId.isEmpty ||
        ledger == null ||
        ledger['_company'] != company ||
        !(ledger['is_posting'] == true || ledger['is_posting'] == 1) ||
        !(ledger['is_active'] == true || ledger['is_active'] == 1) ||
        ledger['account_type'] != 'asset') {
      throw StateError('payment_ledger_required');
    }
    if ((input['nameAr']?.toString().trim() ?? '').isEmpty ||
        (input['code']?.toString().trim() ?? '').isEmpty ||
        !RegExp(r'^\d{4}$').hasMatch('${input['accountLast4'] ?? ''}')) {
      throw StateError('payment_account_fields_required');
    }
    final iconError = validateImageReference(
      input['iconUrl']?.toString(),
      allowLocal: await isLocal(company),
    );
    if (iconError != null) throw StateError('invalid_payment_icon');
    for (final key in ['appUrl', 'storeUrl']) {
      final text = input[key]?.toString().trim() ?? '';
      if (text.isEmpty) continue;
      final uri = Uri.tryParse(text);
      if (uri == null ||
          uri.scheme.isEmpty ||
          (key != 'appUrl' && (uri.scheme != 'https' || uri.host.isEmpty)) ||
          ['javascript', 'data', 'file', 'intent'].contains(uri.scheme)) {
        throw StateError('invalid_payment_link');
      }
    }
    final allowed = paymentCurrencyCodes(
      ledger['currencies'] ?? ledger['currency'],
    );
    if (input.containsKey('supportedCurrencies')) {
      final raw = input['supportedCurrencies'];
      if (raw is! List ||
          raw.any((v) => v is! String || !RegExp(r'^[A-Z]{3}$').hasMatch(v))) {
        throw StateError('payment_currency_mismatch');
      }
    }
    final selected = input.containsKey('supportedCurrencies')
        ? paymentCurrencyCodes(input['supportedCurrencies'])
        : allowed;
    if (selected.isEmpty || selected.any((c) => !allowed.contains(c))) {
      throw StateError('payment_currency_mismatch');
    }
    final registry = (await store)
        .list('currency')
        .map((r) => '${r['code'] ?? r['id']}')
        .toSet();
    if (input.containsKey('supportedCurrencies') &&
        selected.any((c) => !registry.contains(c))) {
      throw StateError('payment_currency_mismatch');
    }
    return {
      ...input,
      'ledgerAccountId': ledgerId,
      'ledger_account_id': ledgerId,
      'ledger_code': ledger['code'],
      'supported_currencies': selected.join(','),
    };
  }

  Future<List<Map<String, dynamic>>> list(String type, String company) async {
    await authorize(company);
    return (await store)
        .list(type)
        .where((r) => (r['_company'] ?? r['company_id']) == company)
        .toList();
  }

  Future<Map<String, dynamic>> create(
    String type,
    String company,
    Map<String, dynamic> input,
  ) async {
    if (!{'bank_account', 'wallet_account'}.contains(type)) {
      throw StateError('payment_destination_invalid');
    }
    final data = await validate(company, input);
    final provider =
        input[type == 'bank_account' ? 'bankName' : 'providerName']
            ?.toString()
            .trim() ??
        '';
    if (provider.isEmpty) throw StateError('payment_account_fields_required');
    if ((await store)
        .list(type)
        .any(
          (row) =>
              (row['_company'] ?? row['company_id']) == company &&
              row['ledger_account_id'] == data['ledger_account_id'],
        )) {
      throw StateError('payment_account_duplicate');
    }
    final id = 'local-${DateTime.now().microsecondsSinceEpoch}';
    final row = {
      ...data,
      'id': id,
      '_company': company,
      'company_id': company,
      'name_ar': input['nameAr'],
      'name_en': input['nameEn'],
      'bank_name': input['bankName'],
      'provider_name': input['providerName'],
      'account_last4': input['accountLast4'],
      'is_active': true,
    };
    (await store).put(type: type, id: '$company:$id', payload: row);
    return row;
  }

  Future<void> setActive(
    String type,
    String company,
    String id,
    bool active,
  ) async {
    await authorize(company, write: true);
    final local = await store;
    final row = local.get(type, '$company:$id');
    if (row == null || row['_company'] != company) {
      throw StateError('payment_account_not_found');
    }
    local.put(
      type: type,
      id: '$company:$id',
      payload: {...row, 'is_active': active},
    );
  }
}

final paymentDestinationStoreProvider = Provider(PaymentDestinationStore.new);

List<String> paymentCurrencyCodes(Object? value) =>
    (value is List
            ? value.map((e) => e.toString())
            : (value?.toString() ?? '').split(','))
        .map((e) => e.trim().toUpperCase())
        .where((e) => RegExp(r'^[A-Z]{3}$').hasMatch(e))
        .toSet()
        .toList();
