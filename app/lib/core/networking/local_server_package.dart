import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Pins the original, previously released package, not an executable runtime.
/// Validation performs no extraction, process launch, database write or network.
class LocalServerPackage {
  const LocalServerPackage._(this.version, this.sourceCommit, this.bytes);

  static const assetDirectory = 'assets/local_server';
  static const expectedSha256 =
      'fcc85c7cc80a593d9b3fc3d336b0d4fb4550a46405a76b96deec56c825d0e52d';
  static const expectedSourceCommit =
      'c8379a634f26941a0dda6cc07bc1aadde73ecff9';
  final String version;
  final String sourceCommit;
  final int bytes;

  // Never promote an archive or a JSON flag to host/runtime acceptance.
  bool get automaticHostReady => false;

  factory LocalServerPackage.verify(
    Map<String, dynamic> manifest,
    Uint8List archive,
  ) {
    if (manifest['schema_version'] != 1 ||
        manifest['artifact'] != 'alaber-server-b56.zip' ||
        manifest['source_commit'] != expectedSourceCommit ||
        manifest['version'] != '3.1.0+56' ||
        manifest['sha256'] != expectedSha256 ||
        manifest['compressed_bytes'] != archive.length ||
        archive.length > 2 * 1024 * 1024 ||
        sha256.convert(archive).toString() != expectedSha256 ||
        manifest['runtime_included'] != false ||
        manifest['production_dependencies_included'] != false ||
        manifest['automatic_host_ready'] != false ||
        manifest['production_ready'] != false) {
      throw const FormatException('local_server_package_integrity_failed');
    }
    return LocalServerPackage._(
      manifest['version'] as String,
      expectedSourceCommit,
      archive.length,
    );
  }

  static Future<LocalServerPackage> load({AssetBundle? bundle}) async {
    final assets = bundle ?? rootBundle;
    final manifest = jsonDecode(
      await assets.loadString('$assetDirectory/manifest.json'),
    );
    if (manifest is! Map<String, dynamic>) {
      throw const FormatException('local_server_package_manifest_invalid');
    }
    final data = await assets.load('$assetDirectory/alaber-server-b56.zip');
    return LocalServerPackage.verify(
      manifest,
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  }
}

final localServerPackageProvider = FutureProvider<LocalServerPackage>(
  (ref) => LocalServerPackage.load(),
);
