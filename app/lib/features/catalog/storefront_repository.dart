import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/local_offline/local_offline_config.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../accounting/payment_destination_store.dart';
import 'storefront_settings.dart';
import '../company/category_tree_policy.dart';

class StorefrontRepository {
  StorefrontRepository(this.ref);
  final Ref ref;
  static const entity = 'company_storefront';
  bool mayWrite(String company) =>
      ref.read(selectedCompanyProvider) == company &&
      ref.read(paymentDestinationStoreProvider).mayManageNow(company);

  Future<StorefrontDocument> get(String company) async {
    final actor = ref.read(sessionProvider).asData?.value;
    final network = ref.read(networkSettingsProvider);
    final dio = ref.read(dioProvider);
    final base = dio.options.baseUrl;
    final db = await ref.read(localDatabaseProvider.future);
    bool current() =>
        !db.isClosed &&
        ref.read(selectedCompanyProvider) == company &&
        identical(actor, ref.read(sessionProvider).asData?.value) &&
        identical(db, ref.read(localDatabaseProvider).asData?.value) &&
        identical(network, ref.read(networkSettingsProvider)) &&
        identical(dio, ref.read(dioProvider)) &&
        base == dio.options.baseUrl;
    if (!current()) throw StateError('storefront_context_changed');
    final store = LocalEntityStore(db),
        owner = LocalEntityStore(db).get('company', company);
    if (owner == null ||
        owner['id'] != company ||
        [false, 0].contains(owner['is_active'])) {
      throw StateError('storefront_company_required');
    }
    final local = [true, 1].contains(owner['local_only']);
    final cached = store.get(entity, company);
    final fallback = cached == null
        ? StorefrontDocument(company, 0, const StorefrontSettings())
        : StorefrontDocument.parse(cached, company, local: local);
    if (local || localOfflineReview || !network.allowsNetwork) return fallback;
    try {
      final response = await dio.get(
        '/catalog/companies/${Uri.encodeComponent(company)}/storefront',
        options: Options(followRedirects: false),
      );
      if (!current()) throw StateError('storefront_context_changed');
      return StorefrontDocument.parse(response.data, company, local: false);
    } on DioException {
      if (!current()) throw StateError('storefront_context_changed');
      return fallback; // Public presentation fallback only; never save/replay.
    }
  }

  Future<StorefrontDocument> save(
    String company,
    int revision,
    Map<String, dynamic> input,
  ) {
    // Detach the complete draft BEFORE any await; validate images again below.
    final snapshot = jsonDecode(jsonEncode(input)) as Map<String, dynamic>;
    final actor = ref.read(sessionProvider).asData?.value;
    final db = ref.read(localDatabaseProvider).asData?.value;
    final network = ref.read(networkSettingsProvider),
        dio = ref.read(dioProvider);
    final base = dio.options.baseUrl;
    bool current() =>
        db != null &&
        mayWrite(company) &&
        !ref.read(localDatabaseProvider).isLoading &&
        !ref.read(sessionProvider).isLoading &&
        identical(actor, ref.read(sessionProvider).asData?.value) &&
        identical(db, ref.read(localDatabaseProvider).asData?.value) &&
        identical(network, ref.read(networkSettingsProvider)) &&
        identical(dio, ref.read(dioProvider)) &&
        base == dio.options.baseUrl;
    if (!current() || revision < 0 || revision >= 9007199254740991) {
      return Future.error(StateError('storefront_write_context_required'));
    }
    // The existing deferred-write fence rejects a closed DB BEFORE this work
    // or any transport; do not replace it with a cached lifecycle boolean.
    return runRepositoryWork(ref, () async {
      if (!current()) throw StateError('storefront_context_changed');
      final store = LocalEntityStore(db!);
      final owner = store.get('company', company);
      if (owner == null ||
          owner['id'] != company ||
          [false, 0].contains(owner['is_active'])) {
        throw StateError('storefront_company_required');
      }
      final local = [true, 1].contains(owner['local_only']);
      final settings = StorefrontSettings.parse(snapshot, local: local);
      void checkCategories() {
        final allowed = <String>{};
        for (final row in CategoryTreePolicy.visible(
          store.list('category'),
          company,
        )) {
          if (![false, 0].contains(row['is_active']) &&
              row['local_pending'] != true) {
            allowed.add('${row['id']}');
          }
        }
        if (local &&
            settings.cards.any(
              (c) => c.categoryId.isNotEmpty && !allowed.contains(c.categoryId),
            )) {
          throw StateError('storefront_category_requires_review');
        }
      }

      StorefrontDocument cache(
        StorefrontDocument doc, {
        required bool compare,
      }) => db.transaction(() {
        if (!current()) throw StateError('storefront_context_changed');
        if (db.hasOutstandingSyncOperation(entity, company)) {
          throw StateError('storefront_pending_requires_review');
        }
        final old = store.get(entity, company);
        if (compare &&
            (old == null
                    ? 0
                    : StorefrontDocument.parse(
                        old,
                        company,
                        local: local,
                      ).revision) !=
                revision) {
          throw StateError('storefront_revision_conflict');
        }
        checkCategories();
        store.put(type: entity, id: company, payload: doc.toJson());
        final read = StorefrontDocument.parse(
          store.get(entity, company),
          company,
          local: local,
        );
        if (jsonEncode(read.toJson()) != jsonEncode(doc.toJson())) {
          throw StateError('storefront_readback_failed');
        }
        return read;
      });
      if (local) {
        if (actor == null ||
            db.syncMetadata('local_session_user_id') != actor.id ||
            !mayWrite(company)) {
          throw StateError('storefront_local_authority_required');
        }
        return cache(
          StorefrontDocument(company, revision + 1, settings),
          compare: true,
        );
      }
      if (actor?.isLocalOnly == true ||
          localOfflineReview ||
          !network.allowsNetwork ||
          !network.syncEnabled ||
          db.requiresRestoreReview) {
        throw StateError('storefront_online_required');
      }
      dynamic raw;
      try {
        raw = (await dio.put(
          '/catalog/companies/${Uri.encodeComponent(company)}/storefront',
          data: {'expectedRevision': revision, 'settings': settings.toJson()},
          options: Options(followRedirects: false),
        )).data;
      } on DioException catch (e) {
        if ([
          400,
          401,
          403,
          404,
          409,
          413,
          422,
        ].contains(e.response?.statusCode)) {
          rethrow;
        }
        throw StateError('storefront_ack_uncertain');
      }
      try {
        if (!current()) throw StateError('storefront_context_changed');
        final verified = StorefrontDocument.parse(raw, company, local: false);
        if (verified.revision != revision + 1 ||
            jsonEncode(verified.settings.toJson()) !=
                jsonEncode(settings.toJson())) {
          throw StateError('storefront_ack_mismatch');
        }
        return cache(verified, compare: false);
      } catch (_) {
        throw StateError('storefront_ack_uncertain');
      }
    }, isAllowed: current);
  }
}

final storefrontRepositoryProvider = Provider(
  (ref) => StorefrontRepository(ref),
);
final storefrontProvider = FutureProvider.autoDispose
    .family<StorefrontDocument, String>((ref, company) {
      ref.watch(sessionProvider);
      ref.watch(selectedCompanyProvider);
      ref.watch(localDatabaseProvider);
      ref.watch(networkSettingsProvider);
      return ref.watch(storefrontRepositoryProvider).get(company);
    });
