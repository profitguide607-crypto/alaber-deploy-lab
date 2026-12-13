import 'dart:convert';
import 'dart:io';

import 'package:app/core/networking/local_server_package.dart';
import 'package:app/core/routing/app_preferences.dart';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final manifestFile = File('assets/local_server/manifest.json');
  final archiveFile = File('assets/local_server/alaber-server-b56.zip');
  Map<String, dynamic> manifest() =>
      jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;

  test('original b56 archive is pinned and never claims a running host', () {
    final bytes = archiveFile.readAsBytesSync();
    final package = LocalServerPackage.verify(manifest(), bytes);
    expect(package.version, '3.1.0+56');
    expect(package.bytes, bytes.length);
    expect(package.automaticHostReady, isFalse);
    final entries = ZipDecoder().decodeBytes(bytes, verify: true);
    final names = entries.files.map((file) => file.name).toSet();
    expect(names, contains('server/dist/main.js'));
    expect(names, contains('server/package-lock.json'));
    expect(names, isNot(contains('.env')));
    expect(names.where((name) => name.contains('/node_modules/')), isEmpty);
    expect(names.where((name) => name.endsWith('.sqlite')), isEmpty);
  });

  test('tampered bytes and manifest are rejected without extraction', () {
    final bytes = archiveFile.readAsBytesSync();
    bytes[bytes.length ~/ 2] ^= 1;
    expect(
      () => LocalServerPackage.verify(manifest(), bytes),
      throwsFormatException,
    );
    final wrong = manifest()..['automatic_host_ready'] = true;
    expect(
      () => LocalServerPackage.verify(wrong, archiveFile.readAsBytesSync()),
      throwsFormatException,
    );
    final wrongSource = manifest()..['source_commit'] = 'untrusted';
    expect(
      () =>
          LocalServerPackage.verify(wrongSource, archiveFile.readAsBytesSync()),
      throwsFormatException,
    );
  });

  test('package is in the actual Flutter asset bundle', () async {
    final package = await LocalServerPackage.load(bundle: rootBundle);
    expect(package.sourceCommit, LocalServerPackage.expectedSourceCommit);
    expect(package.automaticHostReady, isFalse);
  });

  test(
    'explicit local link applies to main and customer roles without grants',
    () {
      const defaults = NetworkSettings.defaults();
      for (final role in DeviceRole.values) {
        final local = defaults.copyWith(
          deviceRole: role,
          preferredLink: SyncLink.localServer,
          localCoordinatorUrl: 'http://192.168.20.7:3000/v1',
          cloudApiBaseUrl: 'https://example.invalid/v1',
        );
        expect(local.effectiveApiBaseUrl, 'http://192.168.20.7:3000/v1');
        expect(local.effectiveApiBaseUrlSource, 'localCoordinatorUrl');
        expect(local.syncEnabled, isFalse);
        expect(local.mode, NetworkMode.offline);
      }
      expect(defaults.usesLocalCoordinator, isFalse);
      expect(
        defaults.copyWith(deviceRole: DeviceRole.terminal).usesLocalCoordinator,
        isTrue,
      );
      expect(defaults.deviceRole, DeviceRole.mainServer);
    },
  );
}
