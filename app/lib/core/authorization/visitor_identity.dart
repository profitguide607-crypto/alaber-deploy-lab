import '../database/local_entity_store.dart';
import '../../features/auth/auth_repository.dart';
import 'access_registry.dart';

/// A visible shared role, NOT a shared account. The workspace keeps a stable
/// opaque principal; legacy IDs remain unchanged and are never renumbered.
class VisitorIdentity {
  VisitorIdentity(this.store);
  final LocalEntityStore store;

  Map<String, dynamic> policyView(String companyId) {
    final policy = store.get('visitor_policy', companyId);
    final permissions = policy == null
        ? guestPermissionCeiling.toList()
        : (policy['permissions'] as List? ?? const [])
              .map((e) => e.toString())
              .where(guestPermissionCeiling.contains)
              .toList();
    return {
      'id': guestPolicyId,
      'display_name': 'عميل زائر',
      'email': '',
      'is_guest': true,
      'local_only': true,
      'is_active': policy?['is_active'] != false,
      'companyRoles': [
        {
          'companyId': companyId,
          'roles': ['guest'],
          'permissions': permissions,
        },
      ],
    };
  }

  void updatePolicy(
    String companyId, {
    List<String>? permissions,
    bool? isActive,
    required String actorId,
  }) {
    if (permissions != null &&
        permissions.any((p) => !guestPermissionCeiling.contains(p))) {
      throw StateError('guest_admin_permission_forbidden');
    }
    final previous = policyView(companyId);
    final scope = (previous['companyRoles'] as List).first as Map;
    final next = {
      'permissions': permissions ?? scope['permissions'],
      'is_active': isActive ?? previous['is_active'],
    };
    store.put(type: 'visitor_policy', id: companyId, payload: next);
    store.put(
      type: 'audit_event',
      id: 'visitor-policy-${DateTime.now().microsecondsSinceEpoch}',
      payload: {
        'actor_id': actorId,
        'company_id': companyId,
        'action': 'visitor_policy_changed',
        'before': previous,
        'after': next,
      },
    );
  }

  SessionUser session() {
    final roles = <String, CompanyRoleScope>{};
    var enabled = false;
    for (final company in store.list('company')) {
      if (company['is_active'] == false || company['is_active'] == 0) continue;
      final id = company['id'].toString();
      final policy = policyView(id);
      if (policy['is_active'] == false) continue;
      enabled = true;
      roles[id] = CompanyRoleScope.fromJson(
        (policy['companyRoles'] as List).first as Map<String, dynamic>,
      );
    }
    return SessionUser(
      id: store.database.visitorPrincipalId(),
      email: '',
      displayName: 'عميل زائر',
      isGuest: true,
      isLocalOnly: true,
      isActive: enabled,
      companyRoles: roles,
    );
  }
}
