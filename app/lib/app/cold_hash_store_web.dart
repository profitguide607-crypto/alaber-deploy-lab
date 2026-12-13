import 'package:web/web.dart' as web;

/// Reads and clears the cold deep-link hash persisted by `alaber_startup.js`
/// before engine history setup can strip the URL fragment. Storage-disabled
/// browsers fall back to the live fragment only.
String? readAndClearColdHash() {
  try {
    final stored = web.window.sessionStorage.getItem('alaber-cold-hash');
    if (stored != null) {
      web.window.sessionStorage.removeItem('alaber-cold-hash');
    }
    return stored;
  } catch (_) {
    return null; // privacy mode / blocked storage: live fragment only
  }
}
