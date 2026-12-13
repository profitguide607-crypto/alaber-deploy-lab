import 'package:app/core/networking/native_host_build_pin_io.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('alaber/native_host');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  test('native signed-build pin is read without launching a process', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return {
        'manifestPin': 'a' * 64,
        'platform': 'android',
        'authorityReady': false,
      };
    });
    expect(await nativeHostBundledPin(channel: channel), 'a' * 64);
    expect(calls, ['buildInfo']);
  });
  for (final value in [
    {'manifestPin': '', 'platform': 'android', 'authorityReady': false},
    {'manifestPin': 'bad', 'platform': 'android', 'authorityReady': false},
    {'manifestPin': 'a' * 64, 'platform': 'ios', 'authorityReady': false},
    {'manifestPin': 'a' * 64, 'platform': 'android', 'authorityReady': true},
  ]) {
    test('invalid build metadata never enables native host $value', () async {
      messenger.setMockMethodCallHandler(channel, (call) async => value);
      expect(await nativeHostBundledPin(channel: channel), isEmpty);
    });
  }
  test('older client without bundled runtime stays safely disabled', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => throw MissingPluginException(),
    );
    expect(await nativeHostBundledPin(channel: channel), isEmpty);
  });
}
