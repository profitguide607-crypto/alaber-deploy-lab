import 'device_identity_keys.dart';
import 'device_identity_platform_native.dart'
    if (dart.library.js_interop) 'device_identity_platform_web.dart'
    as platform;

IdentityDeviceKeys createIdentityDeviceKeys() => platform.createKeys();
