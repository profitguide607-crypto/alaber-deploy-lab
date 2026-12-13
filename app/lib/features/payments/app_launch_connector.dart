import 'package:url_launcher/url_launcher.dart';

import 'dart:async';

import 'package:flutter/services.dart';

class AppLaunchProvider {
  const AppLaunchProvider({
    required this.id,
    required this.label,
    required this.packageName,
    required this.uriTemplate,
  });
  final String id, label, packageName, uriTemplate;
  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'packageName': packageName,
    'uriTemplate': uriTemplate,
  };
}

class AppLaunchCandidate {
  const AppLaunchCandidate({
    required this.provider,
    required this.packageName,
    required this.label,
  });
  final AppLaunchProvider provider;
  final String packageName, label;
  factory AppLaunchCandidate.fromJson(
    Map<String, dynamic> j,
    List<AppLaunchProvider> providers,
  ) {
    final p = providers.firstWhere(
      (x) => x.id == j['id'],
      orElse: () => AppLaunchProvider(
        id: '${j['id']}',
        label: '${j['label']}',
        packageName: '${j['packageName']}',
        uriTemplate: 'alaberpay://pay',
      ),
    );
    return AppLaunchCandidate(
      provider: p,
      packageName: '${j['packageName']}',
      label: '${j['label']}',
    );
  }
}

class AppLaunchResult {
  const AppLaunchResult({required this.status, this.returnUri});
  final String status;
  final String? returnUri;
}

class AppLaunchConnector {
  /// Opening an app does not prove or approve a payment.
  static Future<bool> openConfigured({
    required String appUrl,
    required String storeUrl,
  }) async {
    final app = Uri.tryParse(appUrl);
    final store = Uri.tryParse(storeUrl);
    if (app != null &&
        app.scheme.isNotEmpty &&
        !['javascript', 'file', 'data', 'intent'].contains(app.scheme)) {
      try {
        if (await canLaunchUrl(app) &&
            await launchUrl(app, mode: LaunchMode.externalApplication)) {
          return true;
        }
        // Visibility restrictions may make canLaunchUrl false even when installed.
        if (await launchUrl(app, mode: LaunchMode.externalApplication)) {
          return true;
        }
      } catch (_) {
        /* Fall through to the configured store. */
      }
    }
    if (store?.scheme != 'https' || store!.host.isEmpty) return false;
    try {
      return await launchUrl(store, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static const _channel = MethodChannel('com.alaber.app/app_launch_connector');
  static final _returns = StreamController<Uri>.broadcast();
  static bool _ready = false;
  static void initialize() {
    if (_ready) return;
    _ready = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onReturn' && call.arguments is String) {
        final uri = Uri.tryParse(call.arguments as String);
        if (uri != null) _returns.add(uri);
      }
    });
  }

  static Stream<Uri> get returns {
    initialize();
    return _returns.stream;
  }

  static Future<List<AppLaunchCandidate>> discover(
    List<AppLaunchProvider> providers,
  ) async {
    initialize();
    final rows =
        await _channel.invokeMethod<List<dynamic>>('discover', {
          'providers': providers.map((p) => p.toJson()).toList(),
        }) ??
        const [];
    return rows
        .whereType<Map>()
        .map(
          (j) =>
              AppLaunchCandidate.fromJson(j.cast<String, dynamic>(), providers),
        )
        .toList();
  }

  static Future<AppLaunchResult> launch({
    required AppLaunchCandidate candidate,
    required String methodId,
    required String intentId,
    required String nonce,
    required String orderId,
    required String invoiceId,
    required int amountMinor,
    required String currency,
  }) async {
    initialize();
    final uri = Uri.parse(candidate.provider.uriTemplate).replace(
      queryParameters: {
        'method_id': methodId,
        'intent_id': intentId,
        'order_id': orderId,
        'invoice_id': invoiceId,
        'amount_minor': '$amountMinor',
        'currency': currency,
        'return_uri':
            'alaberpay://return/payment?intent_id=${Uri.encodeComponent(intentId)}&nonce=${Uri.encodeComponent(nonce)}',
        'nonce': nonce,
      },
    );
    final result =
        await _channel.invokeMethod<Map<dynamic, dynamic>>('launch', {
          'packageName': candidate.packageName,
          'uri': uri.toString(),
        }) ??
        const {};
    return AppLaunchResult(
      status: '${result['status'] ?? 'awaiting_verification'}',
    );
  }

  static void dispose() {
    _returns.close();
  }
}
