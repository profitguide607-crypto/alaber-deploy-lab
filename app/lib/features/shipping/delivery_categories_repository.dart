import '../../core/networking/command_decision.dart';
import '../../core/database/command_decision_store.dart';
import '../../core/networking/api_client.dart';
import '../../core/authorization/visitor_identity.dart';

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../../core/sync/address_outbox_protocol.dart';
import '../auth/auth_repository.dart';
import 'delivery_categories.dart';

part 'delivery_category_decision_review.dart';

final deliveryCategoriesRepositoryProvider = Provider(
  DeliveryCategoriesRepository.new,
);
final approvedDeliveryCategoriesProvider =
    FutureProvider.family<
      List<DeliveryCategory>,
      ({String company, bool admin})
    >((ref, key) {
      ref.watch(sessionProvider);
      ref.watch(localDatabaseProvider);
      ref.watch(networkSettingsProvider);
      ref.watch(selectedCompanyProvider);
      return ref
          .watch(deliveryCategoriesRepositoryProvider)
          .list(key.company, admin: key.admin);
    });

class DeliveryCategoriesRepository {
  DeliveryCategoriesRepository(this.ref);
  final Ref ref;
  bool local(String company) {
    final db = ref.read(localDatabaseProvider).asData?.value;
    final user = ref.read(sessionProvider).asData?.value;
    if (db == null) return false;
    final row = LocalEntityStore(db).get('company', company);
    return user?.isLocalOnly == true ||
        row?['local_only'] == true ||
        row?['local_only'] == 1;
  }

  bool allowed(String company, {bool admin = false}) {
    try {
      final user = ref.read(sessionProvider).asData?.value;
      final db = ref.read(localDatabaseProvider).asData?.value;
      if (user == null ||
          db == null ||
          !user.isActive ||
          user.mustChangePassword ||
          ref.read(selectedCompanyProvider) != company) {
        return false;
      }
      if (user.isGuest) {
        final visitor = VisitorIdentity(LocalEntityStore(db)).session();
        return !admin &&
            visitor.id == user.id &&
            visitor.hasPermissionFor(company, 'catalog:read');
      }
      final row = user.isLocalOnly
          ? LocalEntityStore(db).get('session_user', user.id)
          : null;
      if (user.isLocalOnly && row == null) return false;
      final actor = row == null ? user : SessionUser.fromJson(row);
      return actor.isActive &&
          !actor.mustChangePassword &&
          actor.hasPermissionFor(
            company,
            admin ? 'companies:manage' : 'catalog:read',
          );
    } catch (_) {
      return false;
    }
  }

  Future<T> _work<T>(
    String company,
    Future<T> Function() action, {
    bool admin = false,
  }) => runRepositoryWork(
    ref,
    action,
    isAllowed: () => allowed(company, admin: admin),
  );
  Future<List<DeliveryCategory>> list(String company, {bool admin = false}) =>
      _work(company, () async {
        final db = await ref.read(localDatabaseProvider.future);
        if (local(company)) {
          return DeliveryCategories.list(
            LocalEntityStore(db),
            company,
            onlyActive: !admin,
          );
        }
        // No fallback to device-managed prices for a company whose authority is the server.
        if (!ref.read(networkSettingsProvider).allowsNetwork) {
          throw StateError('server_shipping_requires_connection');
        }
        final response = await ref
            .read(dioProvider)
            .get<List<dynamic>>(
              '/companies/${Uri.encodeComponent(company)}/delivery-categories',
              queryParameters: {'admin': admin},
            );
        final rows = (response.data ?? [])
            .map((r) => Map<String, dynamic>.from(r as Map))
            .toList();
        if (rows.any(
          (r) =>
              r['company_id'] != company ||
              r['revision'] is! int ||
              r['revision'] < 1 ||
              r['fee_minor'] is! int ||
              r['fee_minor'] < 0 ||
              !RegExp(r'^[A-Z]{3}$').hasMatch('${r['currency']}'),
        )) {
          throw const FormatException('shipping_scope_mismatch');
        }
        return rows.map(DeliveryCategory.fromRow).toList();
      });
  Future<Map<String, dynamic>> options(
    String company,
  ) => _work(company, () async {
    if (local(company)) throw StateError('cloud_shipping_options_only');
    return (await ref
            .read(dioProvider)
            .get<Map<String, dynamic>>(
              '/companies/${Uri.encodeComponent(company)}/delivery-categories/options',
            ))
        .data!;
  }, admin: true);
  List<Map<String, dynamic>> pending(String company) {
    if (!allowed(company, admin: true)) return [];
    final db = ref.read(localDatabaseProvider).asData?.value;
    final actor = ref.read(sessionProvider).asData?.value?.id;
    return db == null
        ? []
        : LocalEntityStore(db)
              .list('delivery_category_intent')
              .where(
                (r) =>
                    r['company_id'] == company &&
                    r['actor_id'] == actor &&
                    r['status'] == 'awaiting_ack',
              )
              .toList();
  }

  Future<void> save(
    String company, {
    String? id,
    required Map<String, dynamic> input,
  }) => _work(company, () async {
    if (local(company)) throw StateError('use_local_shipping_management');
    if (pending(company).isNotEmpty) {
      throw StateError('delivery_category_pending_review');
    }
    final actor = ref.read(sessionProvider).asData!.value!.id;
    final store = LocalEntityStore(
      await ref.read(localDatabaseProvider.future),
    );
    final intent = <String, dynamic>{
      'id': AddressOutboxProtocol.newId('dc-intent'),
      'category_id': id ?? AddressOutboxProtocol.newId('dc'),
      'company_id': company,
      'actor_id': actor,
      'api_destination': requireValidApiBaseUrl(
        ref.read(dioProvider).options.baseUrl,
      ),
      'status': 'awaiting_ack',
      'request': jsonDecode(jsonEncode(input)),
    };
    store.database.transaction(() {
      if (pending(company).isNotEmpty) {
        throw StateError('delivery_category_pending_review');
      }
      store.put(
        type: 'delivery_category_intent',
        id: intent['id'],
        payload: intent,
      );
    });
    await _send(store, intent);
  }, admin: true);
  Future<void> retry(String company, String intentId) =>
      _work(company, () async {
        final intent = pending(company)
            .where((r) => r['id'] == intentId)
            .toList();
        if (intent.length != 1) {
          throw StateError('delivery_category_intent_changed');
        }
        await _send(
          LocalEntityStore(await ref.read(localDatabaseProvider.future)),
          intent.single,
        );
      }, admin: true);
  Future<void> _send(
    LocalEntityStore store,
    Map<String, dynamic> intent,
  ) async {
    if (!ref.read(networkSettingsProvider).allowsNetwork ||
        store.database.requiresRestoreReview) {
      throw StateError('shipping_network_quarantined');
    }
    if (intent['actor_id'] != ref.read(sessionProvider).asData?.value?.id ||
        !allowed(intent['company_id'] as String, admin: true) ||
        !identical(
          store.database,
          ref.read(localDatabaseProvider).asData?.value,
        )) {
      throw StateError('shipping_context_changed');
    }
    if (intent['api_destination'] !=
        requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl)) {
      throw StateError('shipping_destination_changed_review_required');
    }
    final input = Map<String, dynamic>.from(intent['request'] as Map);
    final response =
        (await ref
                .read(dioProvider)
                .put<Map<String, dynamic>>(
                  '/companies/${Uri.encodeComponent(intent['company_id'])}/delivery-categories/${Uri.encodeComponent(intent['category_id'])}',
                  data: input,
                  options: Options(
                    headers: {'Idempotency-Key': intent['id']},
                    followRedirects: false,
                    maxRedirects: 0,
                  ),
                ))
            .data;
    if (response == null ||
        response['id'] != intent['category_id'] ||
        response['company_id'] != intent['company_id'] ||
        response['revision'] != input['expectedRevision'] + 1 ||
        response['fee_minor'] != input['feeMinor'] ||
        response['currency'] != input['currency'] ||
        response['name_ar'] != input['nameAr'].toString().trim() ||
        response['service_variant_id'] != input['serviceVariantId'] ||
        response['revenue_account_id'] != input['revenueAccountId'] ||
        response['is_active'] != (input['active'] == true ? 1 : 0)) {
      throw const FormatException('shipping_ack_mismatch');
    }
    if (intent['api_destination'] !=
        requireValidApiBaseUrl(ref.read(dioProvider).options.baseUrl)) {
      throw StateError('command_destination_changed_during_ack');
    }
    persistCommandAcknowledgement(
      store,
      type: 'delivery_category_intent',
      intent: intent,
      result: response,
      confirmedRevision: response['revision'] as int,
    );
    ref.invalidate(approvedDeliveryCategoriesProvider);
  }
}
