/// Platform-neutral accessor for the cold deep-link hash stashed by
/// `alaber_startup.js` in `sessionStorage['alaber-cold-hash']`.
/// Native builds have no sessionStorage: the live URL fragment is the only
/// source, so the stub returns null and the router falls back to `/loading`.
library;

export 'cold_hash_store_native.dart'
    if (dart.library.js_interop) 'cold_hash_store_web.dart';
