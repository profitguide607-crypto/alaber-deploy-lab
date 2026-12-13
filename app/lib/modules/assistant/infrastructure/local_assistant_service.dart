import '../chat_engine/domain/local_store_knowledge.dart';

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/authorization/access_registry.dart';
import '../../../core/database/local_database.dart';
import '../../../core/database/local_entity_store.dart';
import '../../../core/database/repository_write_scope.dart';
import '../../../core/routing/app_preferences.dart';
import '../../../core/session/session_providers.dart';
import '../../../features/auth/auth_repository.dart';
import '../application/local_assistant_engine.dart';
import '../domain/assistant_contracts.dart';
import '../domain/assistant_settings.dart';
import '../domain/assistant_intent.dart';
import '../../../features/payments/local_payment_service.dart';
import 'assistant_commerce_knowledge.dart';
import 'assistant_personal_statement.dart';
import 'assistant_product_knowledge.dart';
import '../domain/assistant_operational_knowledge.dart';
import '../domain/assistant_workflow_knowledge.dart';

final localAssistantServiceProvider = FutureProvider<LocalAssistantService?>((
  ref,
) async {
  final user = ref.watch(sessionProvider).asData?.value;
  final company = ref.watch(selectedCompanyProvider);
  final warehouse = ref.watch(selectedWarehouseProvider);
  final db = await ref.watch(localDatabaseProvider.future);
  if (user == null ||
      company == null ||
      !user.isLocalOnly ||
      user.isGuest ||
      !user.isActive ||
      user.mustChangePassword) {
    return null;
  }
  final store = LocalEntityStore(db);
  final companyRow = store.get('company', company);
  if (companyRow?['local_only'] != true && companyRow?['local_only'] != 1) {
    return null;
  }
  final liveRow = store.get('session_user', user.id);
  if (liveRow == null) return null;
  final live = SessionUser.fromJson(liveRow);
  if (!live.isActive ||
      live.isGuest ||
      live.mustChangePassword ||
      !live.hasPermissionFor(company, 'screen:assistant')) {
    return null;
  }
  final permissions = live.isWorkspaceOwner
      ? registeredPermissions.toSet()
      : (live.companyRoles[company]?.permissions.toSet() ?? <String>{});
  final scope = AssistantScope(
    user: live.id,
    company: company,
    warehouse: warehouse,
    permissions: permissions,
  );
  final settings = AssistantSettings.fromJson(
    store.getScoped('assistant_config', company, 'local-v1'),
  );
  final actorFingerprint = jsonEncode(live.toJson());
  bool contextCurrent(AssistantScope requested) {
    if (!ref.mounted || db.isClosed) return false;
    // A temporary login has a live actor and an empty remember-me marker.
    final remembered = db.syncMetadata('local_session_user_id');
    if (db.isMaintenanceActive ||
        requested.identity != scope.identity ||
        !identical(ref.read(localDatabaseProvider).asData?.value, db) ||
        !identical(ref.read(sessionProvider).asData?.value, user) ||
        ref.read(selectedCompanyProvider) != company ||
        ref.read(selectedWarehouseProvider) != warehouse ||
        (remembered != '' && remembered != live.id)) {
      return false;
    }
    final row = store.get('session_user', live.id);
    if (row == null ||
        jsonEncode(SessionUser.fromJson(row).toJson()) != actorFingerprint) {
      return false;
    }
    return true;
  }

  bool current(AssistantScope requested) =>
      contextCurrent(requested) &&
      jsonEncode(
            AssistantSettings.fromJson(
              store.getScoped('assistant_config', company, 'local-v1'),
            ).toJson(),
          ) ==
          jsonEncode(settings.toJson());

  return LocalAssistantService(
    ref,
    store,
    scope,
    settings,
    current,
    contextCurrent,
  );
});

class LocalAssistantService implements AssistantReadPort {
  LocalAssistantService(
    this.ref,
    this.store,
    this.scope,
    this.settings,
    this.current,
    this.contextCurrent,
  );
  String get greetingName {
    if (!valid) return '';
    final row = store.get('session_user', scope.user);
    final value = '${row?['display_name'] ?? ''}'.trim();
    return String.fromCharCodes(
      value
          .replaceAll(RegExp(r'[\x00-\x1f\u202a-\u202e\u2066-\u2069]'), '')
          .runes
          .take(60),
    );
  }

  final Ref ref;
  final LocalEntityStore store;
  final AssistantScope scope;
  final AssistantSettings settings;
  final AssistantScopeGuard current, contextCurrent;
  bool get valid => current(scope);
  bool get canManage => valid && scope.permissions.contains('companies:manage');
  LocalAssistantEngine get engine => LocalAssistantEngine(
    read: this,
    isCurrent: (s) => settings.enabled && current(s),
  );

  Future<void> archiveExchange(String question, String answer) async {
    if (!valid) throw StateError('assistant_scope_changed');
    await runRepositoryWork(ref, () async {
      if (!valid) throw StateError('assistant_scope_changed');
      final id = DateTime.now().microsecondsSinceEpoch.toString();
      store.put(
        type: 'assistant_chat_archive',
        id: id,
        scope: '${scope.company}:${scope.user}',
        payload: {
          'id': id,
          'company_id': scope.company,
          'user_id': scope.user,
          'question': question,
          'answer': answer,
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'is_archived': true,
          'is_deleted': false,
          'minimum_retention_years': 5,
        },
      );
    }, isAllowed: () => valid);
  }

  List<Map<String, dynamic>> faqs() => canManage
      ? store
            .listScoped('assistant_faq', scope.company)
            .where((r) => r['company_id'] == scope.company)
            .take(100)
            .toList()
      : const [];

  List<Map<String, String>> productCards(List<String> sources) {
    if (!valid ||
        !settings.products ||
        !scope.permissions.contains('catalog:read')) {
      return const [];
    }
    return [
      for (final id in sources.where((s) => s.startsWith('product:')).take(3))
        if (store.get('product', id.substring(8)) case final row?)
          if (row['company_id'] == scope.company &&
              row['warehouse_id'] == scope.warehouse &&
              row['published'] == true &&
              row['state'] == 'published')
            {
              'title': '${row['name_ar'] ?? row['name_en'] ?? ''}',
              'sku': '${row['sku'] ?? ''}',
              'path':
                  '/product/${Uri.encodeComponent('${row['slug'] ?? row['id']}')}',
            },
    ];
  }

  Future<void> configure(AssistantSettings value) async {
    if (![0, 5, 15].contains(value.memoryMinutes)) {
      throw StateError('assistant_settings_invalid');
    }
    await runRepositoryWork(
      ref,
      () async {
        store.put(
          type: 'assistant_config',
          id: 'local-v1',
          scope: scope.company,
          payload: {
            ...value.toJson(),
            'company_id': scope.company,
            'updated_by': scope.user,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
        );
      },
      isAllowed: () =>
          contextCurrent(scope) &&
          scope.permissions.contains('companies:manage'),
    );
    if (ref.mounted) ref.invalidateSelf();
  }

  Future<void> saveDraft(
    String question,
    String answer, {
    List<String> sources = const [],
    String? draftId,
  }) async {
    if (sources.any(
      (s) =>
          ['personal:', 'product:', 'payment:', 'delivery:'].any(s.startsWith),
    )) {
      throw StateError('private_faq_forbidden');
    }
    final q = question.trim(), a = answer.trim();
    if (q.length < 3 ||
        q.length > 240 ||
        a.isEmpty ||
        a.length > 3000 ||
        q.contains('\u0000') ||
        a.contains('\u0000') ||
        sources.length > 5 ||
        (draftId != null &&
            !RegExp(r'^[a-zA-Z0-9_-]{1,96}$').hasMatch(draftId))) {
      throw StateError('assistant_faq_invalid');
    }
    await runRepositoryWork(ref, () async {
      final id = draftId == null
          ? 'faq-${DateTime.now().microsecondsSinceEpoch}'
          : 'faq-request-${LocalEntityStore.scopedId(scope.user, draftId)}';
      final existing = store.getScoped('assistant_faq', scope.company, id);
      if (existing != null) {
        if (draftId != null &&
            existing['created_by'] == scope.user &&
            existing['question'] == q &&
            existing['answer'] == a &&
            jsonEncode(existing['sources']) == jsonEncode(sources)) {
          return;
        }
        throw StateError('assistant_faq_id_conflict');
      }
      if (store.listScoped('assistant_faq', scope.company).length >= 100) {
        throw StateError('assistant_faq_limit');
      }
      store.put(
        type: 'assistant_faq',
        id: id,
        scope: scope.company,
        payload: {
          'id': id,
          'company_id': scope.company,
          'question': q,
          'answer': a,
          'approved': false,
          'published': false,
          'revision': 1,
          'created_by': scope.user,
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'sources': List<String>.unmodifiable(sources),
        },
      );
    }, isAllowed: () => canManage);
    if (ref.mounted) ref.invalidateSelf();
  }

  Future<void> review(String id, {required bool approve}) async {
    if (id.length > 256 || id.isEmpty) {
      throw StateError('assistant_faq_invalid');
    }
    await runRepositoryWork(ref, () async {
      final row = store.getScoped('assistant_faq', scope.company, id);
      if (row == null || row['company_id'] != scope.company) {
        throw StateError('assistant_faq_scope');
      }
      store.put(
        type: 'assistant_faq',
        id: id,
        scope: scope.company,
        payload: {
          ...row,
          'approved': approve,
          'published': false,
          'revision': ((row['revision'] as num?)?.toInt() ?? 0) + 1,
          'reviewed_by': scope.user,
          'reviewed_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
    }, isAllowed: () => canManage);
    if (ref.mounted) ref.invalidateSelf();
  }

  @override
  Future<List<AssistantRecord>> search(
    AssistantScope requested,
    String query,
    int limit,
  ) async {
    if (!settings.enabled || !current(requested)) return const [];
    final intent = assistantIntent(query);
    final intentRows = await AssistantCommerceKnowledge(
      store,
      scope,
      current,
    ).read(intent, payments: ref.read(localPaymentServiceProvider));
    if (!current(requested)) return const [];
    if (intent == AssistantIntent.statement) {
      intentRows.addAll(
        AssistantPersonalStatement(store, scope, current).read(),
      );
    }
    intentRows.addAll(assistantWorkflowKnowledge(scope, intent));
    final operational = assistantOperationalKnowledge(scope.company);
    final source = assistantOperationalSource(intent);
    intentRows.addAll(operational.where((r) => r.id == source));
    final storeKnowledge = store.getScoped(
      'chat_store_knowledge',
      scope.company,
      'settings',
    );
    if (storeKnowledge != null &&
        RegExp('سعر|شحن|توصيل|دفع|خصم|متوفر|دوام|استرجاع|رابط')
            .hasMatch(query)) {
      intentRows.insert(
        0,
        AssistantRecord(
          id: 'guide:store-faq-v2',
          company: scope.company,
          warehouse: scope.warehouse,
          kind: AssistantRecordKind.guide,
          published: true,
          title: 'معرفة المتجر المعتمدة',
          text: '${localStoreAnswer(storeKnowledge, query)['answer']}',
        ),
      );
    }
    final rows = <AssistantRecord>[
      ...intentRows,
      ...operational.where((r) => r.id != source),
    ];
    for (final row
        in store.listScoped('assistant_faq', scope.company).take(100)) {
      if (row['company_id'] != scope.company || row['approved'] != true) {
        continue;
      }
      rows.add(
        AssistantRecord(
          id: '${row['id']}',
          company: scope.company,
          kind: AssistantRecordKind.faq,
          approved: true,
          title: '${row['question'] ?? ''}',
          text: '${row['answer'] ?? ''}',
        ),
      );
    }
    final products = assistantProducts(
      store,
      scope,
      query,
      settings.products,
      current,
    );
    rows.addAll(products);
    if (intent == AssistantIntent.product && products.isEmpty) {
      intentRows.add(
        operational.firstWhere((r) => r.id == 'guide:product-search-v2'),
      );
      rows.add(intentRows.last);
    }
    if (!current(requested)) return const [];
    // A recognized intent returns its own evidence, not every guide sharing
    // generic words such as review/confirm. Product replies remain focused.
    if (products.isNotEmpty &&
        (intent == AssistantIntent.product ||
            intent == AssistantIntent.general)) {
      return products.take(limit.clamp(0, 5)).toList(growable: false);
    }
    if (intentRows.isNotEmpty) {
      return intentRows.take(limit.clamp(0, 5)).toList(growable: false);
    }
    rows.removeWhere(
      (r) =>
          !intentRows.contains(r) &&
          assistantSearchScore(query, r.title, r.text) == 0,
    );
    rows.sort(
      (a, b) =>
          ((intentRows.contains(b) ? 1000 : 0) +
                  assistantSearchScore(query, b.title, b.text))
              .compareTo(
                (intentRows.contains(a) ? 1000 : 0) +
                    assistantSearchScore(query, a.title, a.text),
              ),
    );
    return rows.take(limit.clamp(0, 5)).toList(growable: false);
  }
}
