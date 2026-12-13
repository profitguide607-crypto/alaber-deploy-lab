import '../../core/authorization/access_registry.dart';

import 'package:dio/dio.dart';

import '../../core/networking/api_client.dart';
import '../../core/session/session_storage.dart';
import '../../core/database/workspace_access_error.dart';

class SessionUser {
  const SessionUser({
    required this.id,
    required this.email,
    this.displayName,
    this.phone,
    this.loginIdentifier,
    this.loginPhone,
    this.companyRoles = const {},
    this.mustChangePassword = false,
    this.isLocalAdmin = false,
    this.isActive = true,
    this.isLocalOnly = false,
    this.isGuest = false,
  });
  final String id;
  final String email;
  final String? displayName;
  final String? phone;
  final String? loginIdentifier;

  /// Unique server login alias, NOT the possibly shared contact phone.
  final String? loginPhone;
  final Map<String, CompanyRoleScope> companyRoles;
  final bool mustChangePassword;
  final bool isLocalAdmin;
  final bool isActive;
  final bool isLocalOnly;
  final bool isGuest;
  bool get isDeviceCustomer => id.startsWith('local-account:');
  bool get isCustomerAccount =>
      isDeviceCustomer || id.startsWith('local-customer:');
  bool get isWorkspaceOwner =>
      isLocalAdmin && isLocalOnly && !isGuest && !isCustomerAccount;

  /// مالك الجهاز المحلي يملك كل الصلاحيات افتراضياً؛ المسؤول يخصّص بعد ذلك
  /// لكل مستخدم على حدة. هذا يمنع رسائل «لا توجد شركة متاحة ضمن صلاحياتك».
  bool hasPermissionFor(String companyId, String permission) {
    if (!isActive) return false;
    if (isCustomerAccount &&
        !deviceCustomerPermissionCeiling.contains(permission)) {
      return false;
    }
    if (isWorkspaceOwner) return true;
    return companyRoles[companyId]?.permissions.contains(permission) ?? false;
  }

  bool hasPermissionInAnyCompany(String permission) {
    if (!isActive) return false;
    if (isCustomerAccount &&
        !deviceCustomerPermissionCeiling.contains(permission)) {
      return false;
    }
    if (isWorkspaceOwner) return true;
    return companyRoles.values.any(
      (scope) => scope.permissions.contains(permission),
    );
  }

  bool hasRoleFor(String companyId, String role) =>
      (!isCustomerAccount || role == 'customer') &&
      (companyRoles[companyId]?.roles.contains(role) ?? false);

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'display_name': displayName,
    'phone': phone,
    'login_identifier': loginIdentifier,
    'login_phone': loginPhone,
    'must_change_password': mustChangePassword,
    'is_local_admin': isLocalAdmin,
    'is_active': isActive,
    'local_only': isLocalOnly,
    'is_guest': isGuest,
    'companyRoles': [
      for (final entry in companyRoles.entries)
        {
          'companyId': entry.key,
          'roles': entry.value.roles,
          'permissions': entry.value.permissions,
        },
    ],
  };

  /// A remote profile can never promote itself to the local workspace owner.
  /// Keep the permissive local-backup decoder separate from the network boundary.
  factory SessionUser.fromRemoteJson(Map<String, dynamic> json) {
    final body = json['user'] ?? json;
    if (body is! Map) throw const FormatException('remote_profile_invalid');
    final user = body.cast<String, dynamic>();
    final id = user['id'];
    final validId = RegExp(r'^[A-Za-z0-9._:-]{1,160}$');
    if (id is! String ||
        !validId.hasMatch(id) ||
        user['is_local_admin'] == true ||
        user['local_only'] == true ||
        user['is_guest'] == true ||
        json['is_local_admin'] == true ||
        json['local_only'] == true ||
        json['is_guest'] == true ||
        (user['is_active'] != null && user['is_active'] != true) ||
        (user['status'] != null && user['status'] != 'active')) {
      throw const FormatException('remote_profile_invalid');
    }
    for (final key in [
      'email',
      'display_name',
      'displayName',
      'phone',
      'login_identifier',
      'login_phone',
    ]) {
      if (user[key] != null && user[key] is! String) {
        throw const FormatException('remote_profile_invalid');
      }
    }
    final scopes = user['companyRoles'] ?? json['companyRoles'] ?? const [];
    if (scopes is! List) throw const FormatException('remote_profile_invalid');
    final companies = <String>{};
    for (final scope in scopes) {
      if (scope is! Map ||
          scope['companyId'] is! String ||
          !validId.hasMatch(scope['companyId'] as String) ||
          !companies.add(scope['companyId'] as String)) {
        throw const FormatException('remote_profile_invalid');
      }
      for (final key in ['roles', 'permissions']) {
        final values = scope[key] ?? const [];
        if (values is! List || values.any((v) => v is! String || v.isEmpty)) {
          throw const FormatException('remote_profile_invalid');
        }
      }
    }
    return SessionUser.fromJson(json);
  }

  factory SessionUser.fromJson(Map<String, dynamic> json) {
    final user = (json['user'] as Map?)?.cast<String, dynamic>() ?? json;
    return SessionUser(
      id: user['id']?.toString() ?? '',
      email: user['email']?.toString() ?? '',
      loginIdentifier: user['login_identifier']?.toString(),
      loginPhone: user['login_phone']?.toString(),
      displayName:
          user['display_name']?.toString() ?? user['displayName']?.toString(),
      phone: user['phone']?.toString(),
      mustChangePassword: user['must_change_password'] == true,
      isLocalAdmin: user['is_local_admin'] == true,
      isActive: user['is_active'] != false,
      isGuest: user['is_guest'] == true,
      isLocalOnly: user['local_only'] == true || user['is_local_admin'] == true,
      companyRoles: {
        for (final value
            in (user['companyRoles'] as List? ??
                json['companyRoles'] as List? ??
                const []))
          if (value is Map)
            value['companyId'].toString(): CompanyRoleScope.fromJson({
              ...value.cast<String, dynamic>(),
              if (user['is_local_admin'] == true && user['is_guest'] != true)
                'permissions': registeredPermissions,
            }),
      },
    );
  }
}

class CompanyRoleScope {
  const CompanyRoleScope({this.roles = const [], this.permissions = const []});
  final List<String> roles;
  final List<String> permissions;

  factory CompanyRoleScope.fromJson(Map<String, dynamic> json) =>
      CompanyRoleScope(
        roles: (json['roles'] as List? ?? const [])
            .map((value) => value.toString())
            .toList(),
        permissions: (json['permissions'] as List? ?? const [])
            .map((value) => value.toString())
            .toList(),
      );
}

class AuthSession {
  const AuthSession({
    required this.familyId,
    required this.startedAt,
    required this.expiresAt,
    required this.isCurrent,
  });
  final String familyId;
  final String startedAt;
  final String expiresAt;
  final bool isCurrent;

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
    familyId: json['familyId']?.toString() ?? '',
    startedAt: json['startedAt']?.toString() ?? '',
    expiresAt: json['expiresAt']?.toString() ?? '',
    isCurrent: json['isCurrent'] == true,
  );
}

class AuthRepository {
  AuthRepository(this._dio, this._storage);
  final Dio _dio;
  final SessionStorage _storage;

  Future<SessionUser> signIn(
    String identifier,
    String password, {
    bool remember = true,
    bool allowOfflineNetwork = false,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'identifier': identifier, 'password': password},
      options: Options(extra: {'allowExplicitOnlineAuth': allowOfflineNetwork}),
    );
    final body = response.data!;
    await _saveTokens(
      body,
      authority: response.requestOptions.baseUrl,
      persist: remember,
    );
    try {
      return await currentUser(allowOfflineNetwork: allowOfflineNetwork);
    } catch (_) {
      final current = await _storage.read();
      if (current?.authority ==
              normalizeApiBaseUrl(response.requestOptions.baseUrl) &&
          current?.accessToken == body['accessToken'] &&
          current?.refreshToken == body['refreshToken']) {
        await _storage.clear();
      }
      rethrow;
    }
  }

  Future<SessionUser> register({
    String email = '',
    required String displayName,
    required String password,
    String? phone,
    bool remember = true,
    bool allowOfflineNetwork = false,
    bool allowDuplicateContact = false,
    bool Function()? isCurrent,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/register',
      data: {
        if (email.trim().isNotEmpty) 'email': email.trim(),
        'displayName': displayName,
        'allowDuplicateContact': allowDuplicateContact,
        'password': password,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
      },
      options: Options(extra: {'allowExplicitOnlineAuth': allowOfflineNetwork}),
    );
    if (isCurrent != null && !isCurrent()) {
      throw StateError('registration_context_changed');
    }
    final body = response.data!;
    await _saveTokens(
      body,
      authority: response.requestOptions.baseUrl,
      persist: remember,
    );
    try {
      final user = await currentUser(allowOfflineNetwork: allowOfflineNetwork);
      final current = await _storage.read();
      if ((isCurrent != null && !isCurrent()) ||
          current?.accessToken != body['accessToken'] ||
          current?.refreshToken != body['refreshToken'] ||
          current?.authority !=
              normalizeApiBaseUrl(response.requestOptions.baseUrl)) {
        throw StateError('registration_context_changed');
      }
      return user;
    } catch (_) {
      final current = await _storage.read();
      if (current?.authority ==
              normalizeApiBaseUrl(response.requestOptions.baseUrl) &&
          current?.accessToken == body['accessToken'] &&
          current?.refreshToken == body['refreshToken']) {
        await _storage.clear();
      }
      rethrow;
    }
  }

  Future<SessionUser> currentUser({bool allowOfflineNetwork = false}) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/auth/me',
      options: Options(extra: {'allowExplicitOnlineAuth': allowOfflineNetwork}),
    );
    return SessionUser.fromRemoteJson(response.data ?? const {});
  }

  Future<List<AuthSession>> sessions() async {
    final response = await _dio.get<List<dynamic>>('/auth/sessions');
    return (response.data ?? const [])
        .whereType<Map>()
        .map((item) => AuthSession.fromJson(item.cast<String, dynamic>()))
        .toList();
  }

  /// Changes the password for an authenticated cloud account.
  ///
  /// This deliberately does not update the local credential cache. A cloud
  /// account must be changed by the server, and a failed request must not be
  /// presented as a successful local password change.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _dio.post<void>(
      '/auth/change-password',
      data: {'currentPassword': currentPassword, 'newPassword': newPassword},
    );
  }

  Future<void> revokeSession(String familyId) async {
    await _dio.delete<void>('/auth/sessions/$familyId');
  }

  Future<void> signOut() async {
    final tokens = await _storage.read();
    try {
      if (tokens != null && tokens.authority != null) {
        await _dio.post(
          '/auth/logout',
          data: {'refreshToken': tokens.refreshToken},
          options: Options(extra: {'credentialAuthority': tokens.authority}),
        );
      }
    } on DioException {
      // Local sign-out must not depend on server reachability or token state.
    } finally {
      await _storage.clear();
    }
  }

  Future<void> _saveTokens(
    Map<String, dynamic> json, {
    required String authority,
    bool persist = true,
  }) async {
    final access = json['accessToken'];
    final refresh = json['refreshToken'];
    bool token(Object? value) =>
        value is String &&
        value.isNotEmpty &&
        value.length <= 16384 &&
        !RegExp(r'\s|[\x00-\x1f\x7f]').hasMatch(value);
    if (!token(access) || !token(refresh)) {
      throw const FormatException('Invalid token response');
    }
    await _storage.write(
      SessionTokens(
        accessToken: access as String,
        refreshToken: refresh as String,
        authority: requireValidApiBaseUrl(authority),
      ),
      persist: persist,
    );
  }
}

String authErrorMessage(Object error) {
  if (error is DioException &&
      error.response?.statusCode == 409 &&
      error.response?.data is Map &&
      ((error.response!.data as Map)['code'] ==
              'duplicate_contact_confirmation_required' ||
          (error.response!.data as Map)['message'] ==
              'duplicate_contact_confirmation_required')) {
    return 'duplicate_contact_confirmation_required';
  }

  if (error is WorkspaceAccessError) return error.message;
  if (error is StateError &&
      error.message == 'offline_credentials_not_available') {
    return 'offline_credentials_not_available';
  }
  if (error is StateError && error.message == 'invalid_credentials') {
    return 'invalid_credentials';
  }
  if (error is StateError && error.message == 'account_inactive') {
    return 'account_inactive';
  }
  if (error is DioException && error.response?.statusCode == 401) {
    return 'invalid_credentials';
  }
  if (error is ApiFailure && error.statusCode == 401) {
    return 'invalid_credentials';
  }
  if (error is StateError &&
      const {
        'device_authentication_required',
        'ambiguous_login_identifier',
        'guest_access_disabled',
      }.contains(error.message)) {
    return error.message.toString();
  }
  return error is DioException && error.response == null
      ? 'network_error'
      : 'request_failed';
}

/// Formatting only. National numbers are not assigned an invented country.
String? normalizePhoneLoginIdentifier(String value) {
  if (value.length > 32 ||
      RegExp(r'[\u0000-\u001f\u007f]').hasMatch(value) ||
      !RegExp(r'^\+?[0-9 ()-]+$').hasMatch(value.trim())) {
    return null;
  }
  var phone = value.trim().replaceAll(RegExp(r'[ ()-]'), '');
  if (phone.startsWith('00')) phone = '+${phone.substring(2)}';
  if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(phone) || phone.startsWith('+0')) {
    return null;
  }
  return phone;
}
