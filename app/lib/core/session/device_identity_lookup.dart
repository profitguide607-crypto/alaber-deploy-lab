part of 'device_identity_service.dart';

class LocalIdentityChoice {
  const LocalIdentityChoice(this.id, this.label);
  final String id, label;
}

extension DeviceIdentityLookup on DeviceIdentityService {
  static String contact(String raw) {
    final value = raw.trim();
    if (value.contains('@')) {
      if (value.length > 254 ||
          !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value)) {
        identityFail('registration_contact_invalid');
      }
      return value.toLowerCase();
    }
    return DeviceIdentityService.phone(value);
  }

  /// Matching a phone/email only chooses a LOCAL key; it never signs anyone in.
  /// Shared contacts return every matching local account: never choose first.
  List<LocalIdentityChoice> findLocalIdentities(String identifier) {
    check();
    final input = identifier.trim();
    if (input.isEmpty || input.length > 254) return const [];
    String? normalized;
    try {
      normalized = contact(input);
    } catch (_) {
      /* opaque account id */
    }
    final choices = <LocalIdentityChoice>[];
    for (final row in store.list('session_user')) {
      if (row['credential_mode'] != 'device-key-v1' ||
          row['is_active'] != true ||
          row['local_only'] != true ||
          row['is_local_admin'] != false) {
        continue;
      }
      final id = row['id'];
      if (id is! String || !id.startsWith('local-account:')) continue;
      var matches = id == input;
      for (final field in ['phone', 'email']) {
        final raw = row[field];
        if (raw is! String || raw.isEmpty || normalized == null) continue;
        try {
          matches = matches || contact(raw) == normalized;
        } catch (_) {}
      }
      if (matches) {
        choices.add(
          LocalIdentityChoice(
            id,
            row['display_name'] as String? ?? 'حساب محلي',
          ),
        );
      }
    }
    for (final row in store.list('session_user')) {
      final id = row['id'];
      final record = id is String
          ? store.get('existing_owner_biometric_v1', id)
          : null;
      if (id is! String || record == null || record['state'] != 'active') {
        continue;
      }
      final user = SessionUser.fromJson(row);
      if (!user.isActive ||
          !user.isLocalOnly ||
          user.isGuest ||
          user.mustChangePassword) {
        continue;
      }
      final aliases = [
        'identifier',
        'login_identifier',
        'email',
        'phone',
        'login_phone',
      ].map((key) => row[key]).whereType<String>().where((v) => v.isNotEmpty);
      final matches =
          id == input ||
          aliases.any((value) {
            if (value.trim().toLowerCase() == input.toLowerCase()) return true;
            try {
              return normalized != null && contact(value) == normalized;
            } catch (_) {
              return false;
            }
          });
      if (matches) {
        choices.add(LocalIdentityChoice(id, user.displayName ?? 'حساب محلي'));
      }
    }
    return List.unmodifiable(choices);
  }
}
