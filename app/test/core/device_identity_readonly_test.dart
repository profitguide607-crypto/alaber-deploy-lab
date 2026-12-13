import 'dart:async';
import 'dart:convert';

import 'package:app/core/database/local_database.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/core/session/device_identity_crypto.dart';
import 'package:app/core/session/device_identity_service.dart';

import 'device_identity_test_support.dart';

void main() {
  late IdentityFixture f;
  setUp(() => f = IdentityFixture());
  tearDown(() => f.close());
  test(
    'real P-256 verifier accepts DER and rejects changed payload/key/signature',
    () {
      final pub = publicVector(BigInt.from(11));
      final proof = signVector(BigInt.from(11), 'public vector');
      expect(identityVerify(pub, 'public vector', proof), isTrue);
      expect(identityVerify(pub, 'other', proof), isFalse);
      expect(
        identityVerify(publicVector(BigInt.from(12)), 'public vector', proof),
        isFalse,
      );
      expect(
        identityVerify(pub, 'public vector', base64Encode([0x30, 0, 0])),
        isFalse,
      );
    },
  );
  test('name and contact enrollment persists identity, audit and independent pin without roles or session', () async {
    final r = await f.enroll();
    final row = f.store.get('session_user', r.user.id)!;
    expect(r.user.isWorkspaceOwner, isFalse);
    expect(r.user.companyRoles, isEmpty);
    expect(row['credential_mode'], 'device-key-v1');
    expect(row['phone_ownership_verified'], isFalse);
    expect(f.db.syncMetadata('local_session_user_id'), isNull);
    expect(f.store.list('identity_device_audit_v1').length, 1);
    expect(f.trust.pins.length, 1);
    expect(
      jsonEncode(f.store.list('device_identity_v1')),
      isNot(contains(r.recoveryCode)),
    );
    expect(f.db.pendingSyncCount(), 0);
    expect(f.store.list('customer'), isEmpty);
  });
  for (final value in ['', '12', 'abc', '+012345678', '1\n2345678']) {
    test(
      'invalid phone rejected before native operation: ${jsonEncode(value)}',
      () async {
        await expectLater(
          f.service.enroll(name: 'Public vector', contact: value),
          throwsStateError,
        );
        expect(f.keys.created, 0);
        expect(f.store.list('session_user'), isEmpty);
      },
    );
  }
  test('no country guessed for contacts; 00 prefix canonicalized', () {
    expect(DeviceIdentityService.phone('00967777123456'), '+967777123456');
    expect(DeviceIdentityService.phone('0777123456'), '0777123456');
  });
  test(
    'duplicate contact requires explicit consent and never merges accounts',
    () async {
      final a = await f.enroll();
      await expectLater(f.enroll(), throwsStateError);
      final b = await f.enroll(duplicate: true);
      expect(a.user.id, isNot(b.user.id));
      expect(f.store.list('session_user').length, 2);
      expect(b.user.companyRoles, isEmpty);
    },
  );
  test('no hardware or cancelled biometric creates no account', () async {
    f.keys.hardware = false;
    await expectLater(f.enroll(), throwsStateError);
    expect(f.store.list('session_user'), isEmpty);
    expect(f.keys.deleted, 1);
    f.keys.hardware = true;
    f.keys.reject = true;
    await expectLater(f.enroll(), throwsStateError);
    expect(f.store.list('session_user'), isEmpty);
  });
  test('secure trust write failure never publishes an account', () async {
    f.trust.failBefore = true;
    await expectLater(f.enroll(), throwsStateError);
    expect(f.store.list('session_user'), isEmpty);
    expect(f.keys.deleted, 1);
  });
  test(
    'enrollment audit failure rolls identity writes back atomically',
    () async {
      f.store.list('session_user');
      f.raw.execute(
        "CREATE TRIGGER deny_identity_audit BEFORE INSERT ON entity_records WHEN NEW.entity_type='identity_device_audit_v1' BEGIN SELECT RAISE(ABORT,'test'); END",
      );
      await expectLater(f.enroll(), throwsA(anything));
      expect(f.store.list('session_user'), isEmpty);
      expect(f.store.list('device_identity_v1'), isEmpty);
    },
  );
  for (final which in ['context', 'restore', 'maintenance', 'expiry']) {
    test('changed $which during biometric wait rejects enrollment', () async {
      f.keys.afterSign = () async {
        if (which == 'context') f.current = false;
        if (which == 'restore') {
          f.db.setSyncMetadata('restore_review_required', 'yes');
        }
        if (which == 'maintenance') f.db.beginMaintenance();
        if (which == 'expiry') f.time = f.time.add(const Duration(minutes: 3));
      };
      await expectLater(f.enroll(), throwsA(anything));
      expect(f.store.list('session_user'), isEmpty);
    });
  }
  test('fresh nonce on every login and old proof cannot be replayed', () async {
    final r = await f.enroll();
    await f.service.authenticate(r.user.id);
    final first = f.keys.messages.last;
    await f.service.authenticate(r.user.id);
    expect(f.keys.messages.last, isNot(first));
    f.keys.replay = true;
    await expectLater(f.service.authenticate(r.user.id), throwsStateError);
  });
  test(
    'full SQLite record rollback cannot overwrite an independent trust pin',
    () async {
      final r = await f.enroll();
      final old = f.store.get('device_identity_v1', r.user.id)!;
      await f.service.recover(r.user.id, r.recoveryCode);
      f.store.put(type: 'device_identity_v1', id: r.user.id, payload: old);
      await expectLater(f.service.authenticate(r.user.id), throwsStateError);
    },
  );
  test('missing pin is never re-created or rebound on login', () async {
    final r = await f.enroll();
    f.trust.pins.clear();
    await expectLater(f.service.authenticate(r.user.id), throwsStateError);
    expect(f.trust.pins, isEmpty);
  });
  test(
    'local privilege or company-role injection rejected before signature',
    () async {
      final r = await f.enroll();
      final row = f.store.get('session_user', r.user.id)!;
      f.store.put(
        type: 'session_user',
        id: r.user.id,
        payload: {...row, 'is_local_admin': true},
      );
      final n = f.keys.messages.length;
      await expectLater(f.service.authenticate(r.user.id), throwsStateError);
      expect(f.keys.messages.length, n);
    },
  );
  test(
    'revocation stops the old device key without deleting account data',
    () async {
      final r = await f.enroll();
      await f.service.revoke(r.user.id);
      await expectLater(f.service.authenticate(r.user.id), throwsStateError);
      expect(f.store.get('session_user', r.user.id), isNotNull);
      expect(f.store.get('device_identity_v1', r.user.id)!['state'], 'revoked');
    },
  );
  test(
    'recovery rotates key and one-use recovery code without granting roles',
    () async {
      final r = await f.enroll();
      final old = f.store.get('device_identity_v1', r.user.id)!;
      await f.service.revoke(r.user.id);
      final next = await f.service.recover(r.user.id, r.recoveryCode);
      expect(next.recoveryCode, isNot(r.recoveryCode));
      expect(next.user.id, r.user.id);
      expect(next.user.companyRoles, isEmpty);
      expect(f.keys.secrets.containsKey(old['key_id']), isFalse);
      await expectLater(
        f.service.recover(r.user.id, r.recoveryCode),
        throwsStateError,
      );
      expect((await f.service.authenticate(r.user.id)).id, r.user.id);
    },
  );
  test('wrong recovery code performs no native operation', () async {
    final r = await f.enroll();
    final n = f.keys.created;
    await expectLater(
      f.service.recover(r.user.id, 'R1-${'0' * 64}'),
      throwsStateError,
    );
    expect(f.keys.created, n);
  });
  test('lost trust write acknowledgment resumes committed recovery without old-code replay', () async {
    final r = await f.enroll();
    f.trust.failAfter = true;
    await expectLater(
      f.service.recover(r.user.id, r.recoveryCode),
      throwsStateError,
    );
    f.trust.failAfter = false;
    expect((await f.service.authenticate(r.user.id)).id, r.user.id);
    expect(f.store.get('device_identity_pending_v1', r.user.id), isNull);
    await expectLater(
      f.service.recover(r.user.id, r.recoveryCode),
      throwsStateError,
    );
  });
  test('failure before trust advance aborts pending recovery and preserves prior usable key', () async {
    final r = await f.enroll();
    final old = f.store.get('device_identity_v1', r.user.id)!;
    f.trust.failBefore = true;
    await expectLater(
      f.service.recover(r.user.id, r.recoveryCode),
      throwsStateError,
    );
    f.trust.failBefore = false;
    expect((await f.service.authenticate(r.user.id)).id, r.user.id);
    expect(
      f.store.get('device_identity_v1', r.user.id)!['key_id'],
      old['key_id'],
    );
  });
  test('forced stop after pin advance and before final SQLite commit is recoverable', () async {
    final r = await f.enroll();
    f.trust.afterWrite = () async {
      f.current = false;
    };
    await expectLater(
      f.service.recover(r.user.id, r.recoveryCode),
      throwsA(anything),
    );
    f.current = true;
    f.trust.afterWrite = null;
    expect((await f.service.authenticate(r.user.id)).id, r.user.id);
  });
  test(
    'concurrent identity work across service instances fails closed',
    () async {
      final entered = Completer<void>(), release = Completer<void>();
      f.keys.afterSign = () async {
        entered.complete();
        await release.future;
      };
      final pending = f.enroll();
      await entered.future;
      final other = DeviceIdentityService(f.db, f.keys, f.trust, () => true);
      await expectLater(
        other.enroll(name: 'Other user', contact: '+967777000000'),
        throwsStateError,
      );
      release.complete();
      await pending;
    },
  );
  test('recovery code can be renewed using the current biometric key without exposing an old secret', () async {
    final initial = await f.enroll();
    final renewed = await f.service.rotateRecovery(initial.user.id);
    expect(renewed.recoveryCode, isNot(initial.recoveryCode));
    await expectLater(
      f.service.recover(initial.user.id, initial.recoveryCode),
      throwsStateError,
    );
    expect(
      (await f.service.recover(initial.user.id, renewed.recoveryCode)).user.id,
      initial.user.id,
    );
  });
  test('lost rotation response is recoverable with the active key and another signed rotation', () async {
    final initial = await f.enroll();
    f.trust.failAfter = true;
    await expectLater(
      f.service.rotateRecovery(initial.user.id),
      throwsStateError,
    );
    f.trust.failAfter = false;
    final renewed = await f.service.rotateRecovery(initial.user.id);
    expect(
      (await f.service.recover(initial.user.id, renewed.recoveryCode)).user.id,
      initial.user.id,
    );
  });
  test('revoked key cannot renew recovery credentials', () async {
    final initial = await f.enroll();
    await f.service.revoke(initial.user.id);
    await expectLater(
      f.service.rotateRecovery(initial.user.id),
      throwsStateError,
    );
  });
}
