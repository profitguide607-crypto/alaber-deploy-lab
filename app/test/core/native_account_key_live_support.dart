import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:app/core/networking/native_identity_transport.dart';
import 'package:app/core/networking/native_identity_crypto.dart';
import 'package:app/features/account/native_identity_import_service.dart';

import 'native_definition_test_support.dart';
import 'workspace_scope_test_support.dart';

class _KeyRealHttp extends HttpOverrides {}

/// Real production seal/HTTP/route/database, restricted to definition metadata; platform host launch is substituted, not claimed as device proof.
class NativeAccountKeyLiveFixture {
  NativeAccountKeyLiveFixture({this.configure, this.fullApp = false});
  final bool fullApp;
  final void Function(NativeDefinitionFixture)? configure;
  final x = NativeDefinitionFixture();
  Process? _host;
  StreamSubscription<String>? _output;
  StreamSubscription<List<int>>? _errors;
  final _events = StreamController<Map<String, dynamic>>();
  StreamIterator<Map<String, dynamic>>? _iterator;
  late Uri endpoint;
  late String workspace;
  late int bootSchema;
  final secret = List.generate(
    32,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  Map<String, dynamic>? committed;
  Future<Map<String, dynamic>> Function(Map<String, dynamic>)? transform;

  Future<void> initialize() async {
    await x.initialize();
    configure?.call(x);
    final identity = await x.native.service.preview(scopePassword);
    workspace = identity.workspaceId;
    _host = await Process.start(
      'node',
      ['test/fixtures/native-account-key-host.mjs'],
      workingDirectory: '${Directory.current.parent.path}/server',
      includeParentEnvironment: false,
      environment: {'PATH': Platform.environment['PATH'] ?? '/usr/bin:/bin'},
    );
    _output = _host!.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          try {
            _events.add(Map<String, dynamic>.from(jsonDecode(line) as Map));
          } on FormatException {
            _events.addError(StateError('invalid metadata host response'));
          } on TypeError {
            _events.addError(StateError('invalid metadata host response type'));
          }
        }, onDone: () => unawaited(_events.close()));
    _errors = _host!.stderr.listen((_) {});
    _iterator = StreamIterator(_events.stream);
    final ready = await metadata({
      'secret': secret,
      'workspaceId': workspace,
      'fullApp': fullApp,
    });
    final schema = ready['schema'];
    if (schema is! int ||
        schema < 83 ||
        ready['fullApp'] != fullApp ||
        (ready['deferred'] as List).isNotEmpty) {
      throw StateError('approved native bootstrap required');
    }
    bootSchema = schema;
    endpoint = Uri.parse('${ready['root']}/v1/');
    x.native.process.respond = (payload, current) async {
      if (payload['protocol'] == 'native-account-keys-approval2-v1') {
        committed = Map.from(payload);
      }
      final result = await send(payload, current);
      return transform == null ? result : transform!(result);
    };
    await x.native.service.confirm(identity);
    await x.native.service.confirm(await x.preview());
  }

  Future<Map<String, dynamic>> send(
    Map<String, dynamic> payload, [
    void Function()? current,
  ]) => HttpOverrides.runZoned(
    () => transferNativeIdentity(
      endpoint: endpoint,
      launchNonce: secret,
      workspaceId: workspace,
      payload: payload,
      assertCurrent: current ?? () {},
    ),
    createHttpClient: (context) => _KeyRealHttp().createHttpClient(context),
  );

  Future<int> rawStatus(
    String path, {
    Map<String, String> headers = const {},
    Map<String, dynamic>? payload,
    bool badMac = false,
  }) => HttpOverrides.runZoned(() async {
    final client = HttpClient();
    try {
      final request = await client.postUrl(endpoint.resolve(path));
      request.headers.contentType = ContentType.json;
      for (final entry in headers.entries) {
        request.headers.set(entry.key, entry.value);
      }
      if (payload != null) {
        final wire = await sealNativeIdentityPayload(
          payload,
          secret,
          workspace,
        );
        if (badMac) wire['proof'] = '0' * 64;
        request.write(jsonEncode(wire));
      }
      final response = await request.close();
      final status = response.statusCode;
      await response.drain<void>();
      return status;
    } finally {
      client.close(force: true);
    }
  }, createHttpClient: (context) => _KeyRealHttp().createHttpClient(context));

  Future<Map<String, dynamic>> metadata(Map<String, dynamic> command) async {
    _host!.stdin.writeln(jsonEncode(command));
    await _host!.stdin.flush();
    if (!await _iterator!.moveNext().timeout(const Duration(seconds: 30))) {
      final code = await _host!.exitCode.timeout(const Duration(seconds: 5));
      throw StateError('metadata host closed stdout (exit $code)');
    }
    return _iterator!.current;
  }

  Future<NativeIdentityImportReview> parent() => x.preview();
  Future<Map<String, dynamic>> inspect() =>
      metadata({'action': 'inspect', 'prefix': localScopeCompany});
  Map<String, String> get selection => {
    'assets': NativeDefinitionFixture.root,
    'inventory_transit': NativeDefinitionFixture.inventory,
  };
  Future<void> close() async {
    if (_host != null) {
      try {
        _host!.stdin.writeln(jsonEncode({'action': 'stop'}));
        await _host!.stdin.close();
        await _host!.exitCode.timeout(const Duration(seconds: 5));
      } catch (_) {
        _host!.kill(ProcessSignal.sigkill);
        await _host!.exitCode;
      }
    }
    await _iterator?.cancel();
    await _output?.cancel();
    await _errors?.cancel();
    await _events.close();
    x.close();
  }
}
