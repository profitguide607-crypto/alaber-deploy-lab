import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/authorization/permission_policy.dart';
import '../../core/database/local_database.dart';
import '../../core/database/local_entity_store.dart';
import '../../core/database/repository_write_scope.dart';
import '../../core/routing/app_preferences.dart';
import '../../core/session/session_providers.dart';
import '../auth/auth_repository.dart';
import 'category_tree_policy.dart';

class CompanyCategorySnapshot {
  CompanyCategorySnapshot({
    required this.company,
    required this.rows,
    required this.writable,
  });
  final String company;
  final List<Map<String, dynamic>> rows;
  final bool writable;
  LocalDatabase? _database;
  SessionUser? _session;
}

/// Only explicitly local companies can be mutated here. A cached cloud company
/// is read-only, regardless of a user's local administration role.
class CompanyCategoriesRepository {
  CompanyCategoriesRepository(this.ref);
  final Ref ref;

  static bool allowed(
    SessionUser? session,
    SessionUser? actor,
    Map<String, dynamic>? owner,
    String company,
    String? selected, {
    bool write = false,
  }) {
    if (session == null ||
        actor == null ||
        owner == null ||
        owner['id'] != company ||
        company.isEmpty ||
        selected != company ||
        session.id != actor.id ||
        !session.isActive ||
        session.isGuest ||
        session.mustChangePassword ||
        !actor.isActive ||
        actor.isGuest ||
        actor.mustChangePassword ||
        [false, 0].contains(owner['is_active'])) {
      return false;
    }
    for (final user in [session, actor]) {
      if (!PermissionPolicy.route(
        user,
        '/admin/catalog',
        companyId: company,
        availableCompanyIds: [company],
      )) {
        return false;
      }
    }
    return !write ||
        ([true, 1].contains(owner['local_only']) &&
            session.isLocalOnly &&
            actor.isLocalOnly);
  }

  SessionUser _access(
    LocalEntityStore store,
    String company, {
    bool write = false,
  }) {
    final session = ref.read(sessionProvider).asData?.value;
    final owner = store.get('company', company);
    final saved = session == null
        ? null
        : store.get('session_user', session.id);
    final actor = saved == null ? null : SessionUser.fromJson(saved);
    if (!allowed(
          session,
          actor,
          owner,
          company,
          ref.read(selectedCompanyProvider),
          write: write,
        ) ||
        (write &&
            store.database.syncMetadata('local_session_user_id') !=
                session?.id)) {
      throw StateError('category_access_denied');
    }
    return actor!;
  }

  Future<CompanyCategorySnapshot> load(String company) =>
      runRepositoryWork(ref, () async {
        final db = await ref.read(localDatabaseProvider.future);
        final store = LocalEntityStore(db);
        final actor = _access(store, company);
        final local = [
          true,
          1,
        ].contains(store.get('company', company)?['local_only']);
        return CompanyCategorySnapshot(
            company: company,
            rows: List.unmodifiable(
              CategoryTreePolicy.visible(store.list('category'), company),
            ),
            writable:
                local &&
                actor.isLocalOnly &&
                ref.read(sessionProvider).asData?.value?.isLocalOnly == true,
          )
          .._database = db
          .._session = ref.read(sessionProvider).asData?.value;
      });

  bool _same(CompanyCategorySnapshot view) =>
      view._database != null &&
      view._session != null &&
      identical(
        view._database,
        ref.read(localDatabaseProvider).asData?.value,
      ) &&
      identical(view._session, ref.read(sessionProvider).asData?.value) &&
      ref.read(selectedCompanyProvider) == view.company;

  Future<void> _mutation(
    CompanyCategorySnapshot view,
    Future<void> Function() work,
  ) {
    if (!_same(view) || !view.writable) {
      return Future.error(StateError('category_context_changed'));
    }
    return runRepositoryWork(
      ref,
      work,
      isAllowed: () => _same(view) && view.writable,
    );
  }

  Map<String, dynamic> _existing(
    LocalEntityStore store,
    String company,
    String id,
    String expected,
  ) {
    final row = store.get('category', id);
    final candidates = store
        .list('category')
        .where((r) => r['id'] == id)
        .toList();
    if (row == null ||
        row['id'] != id ||
        !CategoryTreePolicy.owned(row, company) ||
        row['local_only'] == false ||
        row['local_pending'] == true ||
        candidates.length != 1 ||
        CategoryTreePolicy.fingerprint(row) != expected) {
      throw StateError('category_review_changed_or_ambiguous');
    }
    _pending(store, id);
    return row;
  }

  void _pending(LocalEntityStore store, String id) {
    if (store.database.hasOutstandingSyncOperation('category', id)) {
      throw StateError('category_pending_review');
    }
  }

  Map<String, dynamic>? _mirror(
    LocalEntityStore store,
    String company,
    String id,
  ) {
    final key = '$company:$id';
    final mirror = store.get('admin_category', key);
    if (store.database.hasOutstandingSyncOperation('admin_category', key) ||
        (mirror != null &&
            (!CategoryTreePolicy.owned(mirror, company) ||
                mirror['id'] != id ||
                mirror['local_only'] == false ||
                mirror['local_pending'] == true))) {
      throw StateError('category_mirror_requires_review');
    }
    return mirror;
  }

  Future<void> save(
    CompanyCategorySnapshot view, {
    String? id,
    String? expected,
    required String name,
    String? parent,
  }) => _mutation(view, () async {
    if (!_same(view) || !view.writable) {
      throw StateError('category_context_changed');
    }
    final db = view._database!;
    final store = LocalEntityStore(db);
    db.transaction(() {
      _access(store, view.company, write: true);
      if (!_same(view)) throw StateError('category_context_changed');
      final value = name.trim();
      if (value.isEmpty || value.length > 160) {
        throw StateError('category_name_invalid');
      }
      final rows = store.list('category');
      final key =
          id ??
          'cat-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(0x7fffffff)}';
      final old = id == null
          ? null
          : _existing(store, view.company, id, expected ?? '');
      if (id == null && db.entityRecord('category', key) != null) {
        throw StateError('category_identity_conflict');
      }
      _pending(store, key);
      final mirror = _mirror(store, view.company, key);
      if (old != null && mirror != null) {
        for (final field in ['name_ar', 'name_en', 'slug']) {
          if (old[field] != mirror[field]) {
            throw StateError('category_mirror_conflict');
          }
        }
        if ((old['parent_id'] ?? old['parentId']) !=
            (mirror['parent_id'] ?? mirror['parentId'])) {
          throw StateError('category_mirror_conflict');
        }
      }
      final parentId = parent?.trim();
      CategoryTreePolicy.validateParent(
        rows: rows,
        company: view.company,
        id: key,
        parent: parentId,
      );
      final payload = <String, dynamic>{
        ...?old,
        'id': key,
        if (old == null) 'local_only': true,
        'name_ar': value,
        'name_en': old?['name_en'] ?? value,
        'slug': old?['slug'] ?? key,
        '_company': view.company,
        'company_id': view.company,
        'parent_id': parentId == null || parentId.isEmpty ? null : parentId,
        if (old?.containsKey('parentId') == true)
          'parentId': parentId == null || parentId.isEmpty ? null : parentId,
      };
      store.put(type: 'category', id: key, payload: payload);
      if (CategoryTreePolicy.fingerprint(store.get('category', key) ?? {}) !=
          CategoryTreePolicy.fingerprint(payload)) {
        throw StateError('category_write_unverified');
      }
      if (mirror != null) {
        final updated = {...mirror, ...payload};
        store.put(
          type: 'admin_category',
          id: '${view.company}:$key',
          payload: updated,
        );
        if (CategoryTreePolicy.fingerprint(
              store.get('admin_category', '${view.company}:$key') ?? {},
            ) !=
            CategoryTreePolicy.fingerprint(updated)) {
          throw StateError('category_mirror_write_unverified');
        }
      }
    });
  });

  Future<void> delete(
    CompanyCategorySnapshot view,
    String id,
    String expected,
  ) => _mutation(view, () async {
    if (!_same(view) || !view.writable) {
      throw StateError('category_context_changed');
    }
    final store = LocalEntityStore(view._database!);
    view._database!.transaction(() {
      _access(store, view.company, write: true);
      if (!_same(view)) throw StateError('category_context_changed');
      for (final config in store.list('company_storefront')) {
        final settings = config['settings'];
        if (settings is! Map || settings['cards'] is! List) {
          throw StateError('storefront_links_require_review');
        }
        for (final card in settings['cards'] as List) {
          if (card is! Map || card['categoryId'] == id) {
            throw StateError('category_used_by_storefront');
          }
        }
      }
      final old = _existing(store, view.company, id, expected);
      final mirror = _mirror(store, view.company, id);
      // Include ambiguous/foreign references: absence of known ownership is
      // never a license to break a historical reference or reassign products.
      CategoryTreePolicy.requireUnreferenced(
        id,
        [...store.list('category'), ...store.list('admin_category')],
        [...store.list('product'), ...store.list('admin_product')],
      );
      store.put(type: 'category', id: id, payload: old, deleted: true);
      if (mirror != null) {
        store.put(
          type: 'admin_category',
          id: '${view.company}:$id',
          payload: mirror,
          deleted: true,
        );
      }
      if (store.get('category', id) != null ||
          (mirror != null &&
              store.get('admin_category', '${view.company}:$id') != null)) {
        throw StateError('category_delete_unverified');
      }
    });
  });
}

final companyCategoriesRepositoryProvider =
    Provider<CompanyCategoriesRepository>(CompanyCategoriesRepository.new);
final companyCategorySnapshotProvider =
    FutureProvider.family<CompanyCategorySnapshot, String>((ref, company) {
      ref.watch(sessionProvider);
      ref.watch(selectedCompanyProvider);
      ref.watch(localDatabaseProvider);
      return ref.watch(companyCategoriesRepositoryProvider).load(company);
    });
