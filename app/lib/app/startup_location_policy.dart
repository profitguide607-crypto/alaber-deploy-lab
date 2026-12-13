/// Pure, testable core of startup route resolution. On the web a cold load can
/// lose its URL fragment before the router reads it (engine history setup has
/// been observed stripping `#/register` live), so `alaber_startup.js` persists
/// the fragment in `sessionStorage['alaber-cold-hash']` and this recovers it
/// exactly once. A live fragment always wins; the store never revives an
/// excluded path (sign-in/loading/change-password/root).
String resolveInitialLocationFor({
  required bool isWeb,
  required String fragment,
  String? storedHash,
}) {
  if (!isWeb) return '/loading';
  final live = fragment.trim();
  if (live.length > 1 && live.startsWith('/')) {
    final path = Uri.parse(live).path;
    if (path != '/' &&
        path != '/loading' &&
        path != '/sign-in' &&
        path != '/change-password') {
      return live;
    }
    return '/loading';
  }
  final stored = storedHash?.trim() ?? '';
  if (stored.length > 1 && stored.startsWith('#')) {
    final value = stored.substring(1);
    final path = Uri.parse(value).path;
    if (path != '/' &&
        path != '/loading' &&
        path != '/sign-in' &&
        path != '/change-password') {
      return value;
    }
  }
  return '/loading';
}
