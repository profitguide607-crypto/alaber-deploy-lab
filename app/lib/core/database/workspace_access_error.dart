/// Stable error codes, safe for the sign-in UI. Never reinterpret a database
/// ownership/security failure as a network failure or open a fallback database.
class WorkspaceAccessError extends StateError {
  WorkspaceAccessError(super.message);
  static const inUse = 'workspace_in_use';
  static const insecure = 'workspace_secure_context_required';
  static const unavailable = 'workspace_lock_unavailable';
  static const openTimedOut = 'workspace_open_timed_out';
  static const openCleanupFailed = 'workspace_open_cleanup_failed';
}
