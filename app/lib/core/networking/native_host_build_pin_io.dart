import 'dart:io';

import 'package:flutter/services.dart';

/// Android pins the bundled manifest in the signed native BuildConfig. Resolve
/// it from the existing private bridge instead of requiring a second, easily
/// forgotten Dart build flag. No endpoint, permission or authority is granted.
Future<String> nativeHostBundledPin({MethodChannel? channel}) async {
  if (!Platform.isAndroid && channel == null) return '';
  try {
    final result = await (channel ?? const MethodChannel('alaber/native_host'))
        .invokeMapMethod<String, dynamic>('buildInfo');
    final pin = result?['manifestPin'];
    if (result?['authorityReady'] != false ||
        result?['platform'] != 'android' ||
        pin is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(pin)) {
      return '';
    }
    return pin;
  } on PlatformException {
    return '';
  } on MissingPluginException {
    return '';
  }
}
