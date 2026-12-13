import 'native_host_status.dart';

class NativeHostProcess {
  Future<NativeHostStatus> start({
    required String capsuleDirectory,
    required String manifestSha256,
    required String dataDirectory,
    required String workspaceId,
  }) async => const NativeHostStatus('unsupported_platform');
  Future<Map<String, dynamic>> importIdentity(
    Map<String, dynamic> payload, {
    required void Function() assertCurrent,
  }) async => throw StateError('native_identity_platform_unsupported');
  Future<void> stop() async {}
}
