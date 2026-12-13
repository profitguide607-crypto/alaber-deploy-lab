Future<Map<String, dynamic>> transferNativeIdentity({
  required Uri endpoint,
  required String launchNonce,
  required String workspaceId,
  required Map<String, dynamic> payload,
  required void Function() assertCurrent,
}) async {
  throw StateError('native_identity_platform_unsupported');
}
