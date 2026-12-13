import 'dart:async';
import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:app/core/database/local_database.dart';
import 'package:app/core/networking/maintenance_network_gate.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/session/session_providers.dart';
import 'package:app/features/auth/auth_repository.dart';
import 'package:app/features/catalog/catalog_upload_transport.dart';
import 'package:app/features/payments/company_media_upload.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guest_authority_test_support.dart';

const owner = SessionUser(
  id: 'existing-owner',
  email: '',
  companyRoles: {
    guestCompany: CompanyRoleScope(
      permissions: ['companies:manage', 'catalog:write'],
    ),
  },
);
final guardProvider = Provider<void Function()>(
  (ref) => captureCatalogUploadGuard(
    ref,
    guestCompany,
    permission: 'companies:manage',
  ),
);
late Uint8List png;
void actor(GuestProbeFixture f, SessionUser? user) =>
    (f.container.read(sessionProvider.notifier) as GuestProbeSession).replace(
      user,
    );
void change(GuestProbeFixture f, String what) {
  if (what == 'company') {
    f.container.read(selectedCompanyProvider.notifier).select('foreign');
  }
  if (what == 'actor') {
    actor(
      f,
      const SessionUser(
        id: 'different-owner',
        email: '',
        companyRoles: {
          guestCompany: CompanyRoleScope(
            permissions: ['companies:manage', 'catalog:write'],
          ),
        },
      ),
    );
  }
  if (what == 'permission') {
    actor(f, const SessionUser(id: 'existing-owner', email: ''));
  }
  if (what == 'restore') f.db.setSyncMetadata('restore_review_required', 'yes');
  if (what == 'endpoint') {
    final settings = f.container.read(networkSettingsProvider);
    (f.container.read(networkSettingsProvider.notifier) as GuestProbeSettings)
        .replace(
          settings.copyWith(
            apiBaseUrl: 'https://other.invalid/v1',
            cloudApiBaseUrl: 'https://other.invalid/v1',
          ),
        );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GuestProbeFixture f;
  setUp(() async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawColor(const ui.Color(0xff16466b), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(2, 2);
    png = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
        .asUint8List();
    image.dispose();
    picture.dispose();
    f = GuestProbeFixture();
    await f.initialize();
    actor(f, owner);
  });
  tearDown(() => f.close());
  for (final mode in [
    'guest',
    'inactive',
    'password-change',
    'no-permission',
    'wrong-company',
    'restore',
  ]) {
    test(
      'company media refuses $mode before requesting storage credentials or queuing bytes',
      () async {
        if (mode == 'guest') {
          actor(f, const SessionUser(id: 'guest', email: '', isGuest: true));
        }
        if (mode == 'inactive') {
          actor(f, const SessionUser(id: 'owner', email: '', isActive: false));
        }
        if (mode == 'password-change') {
          actor(
            f,
            const SessionUser(id: 'owner', email: '', mustChangePassword: true),
          );
        }
        if (mode == 'no-permission') {
          actor(f, const SessionUser(id: 'owner', email: ''));
        }
        if (mode == 'wrong-company') {
          f.container.read(selectedCompanyProvider.notifier).select('foreign');
        }
        if (mode == 'restore') {
          f.db.setSyncMetadata('restore_review_required', 'yes');
        }
        await expectLater(
          f.container
              .read(companyMediaUploaderProvider)
              .upload(
                guestCompany,
                'logo',
                guestCompany,
                png,
                'image/png',
                'logo.png',
              ),
          throwsA(isA<LocalWriteBlocked>()),
        );
        expect(f.adapter.seen, isEmpty);
        expect(f.db.pendingSyncCount(), 0);
      },
    );
  }
  for (final what in [
    'company',
    'actor',
    'permission',
    'endpoint',
    'restore',
  ]) {
    test(
      'captured guard rejects later $what without adopting a new storage context',
      () {
        final ensure = f.container.read(guardProvider);
        ensure();
        change(f, what);
        expect(ensure, throwsA(isA<LocalWriteBlocked>()));
        expect(f.adapter.seen, isEmpty);
      },
    );
    test(
      'delayed company media session rejects changed $what before storage PUT or reference publish',
      () async {
        final entered = Completer<void>(), gate = Completer<void>();
        f.adapter.respond = (options) async {
          entered.complete();
          await gate.future;
          return f.adapter.jsonResponse({});
        };
        final operation = f.container
            .read(companyMediaUploaderProvider)
            .upload(
              guestCompany,
              'logo',
              guestCompany,
              png,
              'image/png',
              'logo.png',
            );
        final rejected = expectLater(
          operation,
          throwsA(isA<LocalWriteBlocked>()),
        );
        await entered.future.timeout(const Duration(seconds: 10));
        change(f, what);
        gate.complete();
        await rejected;
        expect(f.adapter.seen.length, 1);
        expect(f.db.pendingSyncCount(), 0);
      },
    );
  }
  for (final kind in ['bad-purpose', 'wrong-logo', 'path-destination']) {
    test('company upload rejects $kind before first API request', () async {
      await expectLater(
        f.container
            .read(companyMediaUploaderProvider)
            .upload(
              guestCompany,
              kind == 'bad-purpose' ? 'unknown' : 'logo',
              kind == 'wrong-logo'
                  ? 'foreign'
                  : kind == 'path-destination'
                  ? '../foreign'
                  : guestCompany,
              png,
              'image/png',
              'logo.png',
            ),
        throwsFormatException,
      );
      expect(f.adapter.seen, isEmpty);
    });
  }
  test('maintenance cancels and waits for registered uploads before the workspace can proceed', () async {
    final gate = f.container.read(maintenanceNetworkGateProvider),
        token = CancelToken();
    gate.registerTransfer(token);
    var idle = false;
    final waiting = gate.waitUntilTransfersIdle().then((_) => idle = true);
    gate.cancelTransfersForMaintenance();
    expect(token.isCancelled, true);
    await Future<void>.delayed(Duration.zero);
    expect(idle, false);
    gate.unregisterTransfer(token);
    await waiting;
    expect(idle, true);
    f.db.setSyncMetadata('restore_review_required', 'yes');
    expect(gate.context, isNull);
  });
}
