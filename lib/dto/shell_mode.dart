// Persisted routing decision returned by the config backend on the
// first launch.  Once a shell mode is committed to disk we never ask
// the backend again for the lifetime of the install — the mode is
// binding (per gray-flow §9).

enum ShellMode {
  /// Backend accepted the install → show the WebView portal.
  live,

  /// Backend rejected the install → show the arcade forever.
  arcade,

  /// First launch, no verdict yet.
  cold;

  static ShellMode parse(String? raw) {
    switch (raw) {
      case 'live':
        return ShellMode.live;
      case 'arcade':
        return ShellMode.arcade;
      default:
        return ShellMode.cold;
    }
  }

  String get storageKey => switch (this) {
        ShellMode.live => 'live',
        ShellMode.arcade => 'arcade',
        ShellMode.cold => 'cold',
      };
}
