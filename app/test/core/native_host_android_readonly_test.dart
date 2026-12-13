import 'dart:convert';

import 'package:app/core/networking/native_host_android.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// MethodChannel contract only: no Android server/device acceptance claimed here.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('alaber/native_host');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final pin = 'a' * 64, workspace = 'b' * 64;
  setUp(() => messenger.setMockMethodCallHandler(channel, null));
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Map<String, Object> result(MethodCall call) {
    final args = Map<String, dynamic>.from(call.arguments as Map);
    return {
      'code': 'running_quarantined',
      'endpoint': 'http://127.0.0.1:49191/v1/',
      'pid': 900,
      'runtimeVerified': true,
      'authorityReady': false,
      'manifestPin': args['manifestPin'] as String,
      'launchProof': sha256
          .convert(utf8.encode(args['launchNonce'] as String))
          .toString(),
    };
  }

  test(
    'accepts only build-pinned process with launch proof and loopback endpoint',
    () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == 'start' ? result(call) : null;
      });
      final host = NativeAndroidHostProcess(channel: channel);
      final state = await host.start(
        manifestSha256: pin,
        workspaceId: workspace,
      );
      expect(state.running, isTrue);
      expect(state.authorityReady, isFalse);
      expect(state.pid, 900);
      await expectLater(
        host.start(manifestSha256: pin, workspaceId: workspace),
        throwsStateError,
      );
      await host.stop();
      await host.stop();
      expect(calls, ['start', 'stop']);
    },
  );

  for (final change in [
    {'launchProof': 'forged'},
    {'manifestPin': 'forged'},
    {'authorityReady': true},
    {'endpoint': 'http://192.168.1.5:3000/v1/'},
    {'endpoint': 'http://127.0.0.1:49191/v1/?secret=x'},
    {'runtimeVerified': false},
    {'pid': -1},
  ]) {
    test(
      'rejects forged or unsafe native reply $change and confirms stop',
      () async {
        var stops = 0;
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'stop') {
            stops++;
            return null;
          }
          return {...result(call), ...change};
        });
        await expectLater(
          NativeAndroidHostProcess(channel: channel)
              .start(manifestSha256: pin, workspaceId: workspace),
          throwsStateError,
        );
        expect(stops, 1);
      },
    );
  }

  test(
    'failed native stop retains ownership and prevents a replacement host',
    () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'stop') {
          throw PlatformException(code: 'native_host_stop_unconfirmed');
        }
        return result(call);
      });
      final host = NativeAndroidHostProcess(channel: channel);
      await host.start(manifestSha256: pin, workspaceId: workspace);
      await expectLater(host.stop(), throwsA(isA<PlatformException>()));
      await expectLater(
        host.start(manifestSha256: pin, workspaceId: workspace),
        throwsStateError,
      );
    },
  );

  test('invalid workspace/pin never reaches native bridge', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls++;
      return null;
    });
    await expectLater(
      NativeAndroidHostProcess(channel: channel)
          .start(manifestSha256: 'bad', workspaceId: workspace),
      throwsFormatException,
    );
    expect(calls, 0);
  });
}
