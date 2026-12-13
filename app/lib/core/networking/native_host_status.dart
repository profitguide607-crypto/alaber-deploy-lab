class NativeHostStatus {
  const NativeHostStatus(
    this.code, {
    this.endpoint,
    this.pid,
    this.runtimeVerified = false,
  });
  final String code;
  final Uri? endpoint;
  final int? pid;
  final bool runtimeVerified;
  bool get running => code == 'running_quarantined';
  // A running process is not accepted workspace authority or production.
  bool get authorityReady => false;
}
