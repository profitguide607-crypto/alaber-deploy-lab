import 'package:app/core/routing/app_preferences.dart';
import 'package:app/core/networking/api_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the application defaults to offline-only and requires explicit network mode', () {
    const settings = NetworkSettings.defaults();
    expect(settings.mode, NetworkMode.offline);
    expect(settings.isOfflineFirst, isTrue);
    expect(settings.allowsNetwork, isFalse);
    expect(settings.syncEnabled, isFalse);
    expect(settings.syncOnWifiOnly, isFalse);
    expect(settings.preferredLink, SyncLink.automatic);
  });

  test('automatic sync must be explicitly enabled', () {
    const settings = NetworkSettings.defaults();
    final enabled = settings.copyWith(syncEnabled: true);
    expect(enabled.syncEnabled, isTrue);
    expect(enabled.copyWith(mode: NetworkMode.offline).allowsNetwork, isFalse);
  });

  test('effective endpoint follows the device role and management policy', () {
    const defaults = NetworkSettings.defaults();
    final mainServer = defaults.copyWith(
      apiBaseUrl: 'https://legacy.example.test/v1',
      cloudApiBaseUrl: 'https://cloud.example.test/v2/',
      managedByMainServer: true,
    );
    expect(mainServer.effectiveApiBaseUrl, 'https://cloud.example.test/v2');
    expect(mainServer.effectiveApiBaseUrlSource, 'cloudApiBaseUrl');

    final terminal = defaults.copyWith(
      deviceRole: DeviceRole.terminal,
      localCoordinatorUrl: 'http://10.0.0.5:3000/v1/',
      cloudApiBaseUrl: 'https://cloud.example.test/v1',
    );
    expect(terminal.effectiveApiBaseUrl, 'http://10.0.0.5:3000/v1');
    expect(terminal.effectiveApiBaseUrlSource, 'localCoordinatorUrl');

    final managedWeb = defaults.copyWith(
      deviceRole: DeviceRole.customerWeb,
      managedByMainServer: true,
      localCoordinatorUrl: 'http://10.0.0.5:3000/v1',
    );
    expect(managedWeb.effectiveApiBaseUrl, 'http://10.0.0.5:3000/v1');
  });

  test('invalid endpoint values fall back safely and ApiClient rejects unsafe URLs', () {
    const defaults = NetworkSettings.defaults();
    final terminal = defaults.copyWith(
      deviceRole: DeviceRole.terminal,
      localCoordinatorUrl: 'javascript:alert(1)',
      cloudApiBaseUrl: 'https://cloud.example.test/v1',
    );
    expect(terminal.effectiveApiBaseUrl, defaults.localCoordinatorUrl);
    expect(normalizeApiBaseUrl(' https://api.example.test/v1/// '), 'https://api.example.test/v1');
    expect(normalizeApiBaseUrl('https://user:pass@example.test/v1'), isNull);
    final client = ApiClient(baseUrl: ' https://api.example.test/v1/// ');
    expect(client.baseUrl, 'https://api.example.test/v1');
    expect(client.dio.options.baseUrl, 'https://api.example.test/v1');
    expect(() => ApiClient(baseUrl: 'not-a-url'), throwsArgumentError);
  });
}
