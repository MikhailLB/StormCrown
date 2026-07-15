// Small persistence facade.
//
// Two backends:
//   * SharedPreferences — cheap flags, timers.
//   * FlutterSecureStorage — long-lived URLs we don't want to leak to
//     unencrypted backups.  Sensitive URLs never touch SharedPreferences.

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dto/shell_mode.dart';

class VaultStore {
  VaultStore._(this._prefs, this._secure);

  static Future<VaultStore> open() async {
    final prefs = await SharedPreferences.getInstance();
    const secure = FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
    );
    return VaultStore._(prefs, secure);
  }

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure;

  // ── keys ────────────────────────────────────────────────────────────

  static const _kShellMode = 'sc.shell';
  static const _kLandingUrl = 'sc.landing';
  static const _kLandingExpires = 'sc.landing_exp';
  static const _kPromptSkipUntil = 'sc.prompt_skip';
  static const _kPromptGranted = 'sc.prompt_ok';
  static const _kPromptOsDenied = 'sc.prompt_os_denied';
  static const _kFreshPushUrl = 'sc.fresh_push';

  // ── shell mode ──────────────────────────────────────────────────────

  ShellMode readShellMode() => ShellMode.parse(_prefs.getString(_kShellMode));

  Future<void> writeShellMode(ShellMode mode) =>
      _prefs.setString(_kShellMode, mode.storageKey);

  // ── remembered landing URL (secure) ─────────────────────────────────

  Future<String?> readLandingUrl() async => _secure.read(key: _kLandingUrl);

  Future<void> writeLandingUrl(String url) =>
      _secure.write(key: _kLandingUrl, value: url);

  int? readLandingExpires() => _prefs.getInt(_kLandingExpires);

  Future<void> writeLandingExpires(int epoch) =>
      _prefs.setInt(_kLandingExpires, epoch);

  bool isLandingExpired() {
    final exp = readLandingExpires();
    if (exp == null) return true;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return now >= exp;
  }

  // ── notification prompt state ───────────────────────────────────────

  bool isPromptGranted() => _prefs.getBool(_kPromptGranted) ?? false;

  Future<void> setPromptGranted(bool ok) =>
      _prefs.setBool(_kPromptGranted, ok);

  /// See pitfalls §Notification-OS-denied: without this flag we would
  /// re-show the promo screen after 3 days, but the Android OS will
  /// silently refuse to open the system dialog because the user picked
  /// "Don't allow" once.  The screen would look broken.
  bool isPromptOsDenied() => _prefs.getBool(_kPromptOsDenied) ?? false;

  Future<void> markPromptOsDenied() =>
      _prefs.setBool(_kPromptOsDenied, true);

  int? readPromptSkipUntil() => _prefs.getInt(_kPromptSkipUntil);

  Future<void> writePromptSkipUntil(int epoch) =>
      _prefs.setInt(_kPromptSkipUntil, epoch);

  bool shouldShowPrompt() {
    if (isPromptGranted()) return false;
    if (isPromptOsDenied()) return false;
    final skipUntil = readPromptSkipUntil();
    if (skipUntil == null) return true;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return now >= skipUntil;
  }

  // ── cold-tap push URL (one-shot, secure) ────────────────────────────

  Future<void> stashFreshPushUrl(String? url) async {
    if (url == null || url.isEmpty) {
      await _secure.delete(key: _kFreshPushUrl);
    } else {
      await _secure.write(key: _kFreshPushUrl, value: url);
    }
  }

  Future<String?> pluckFreshPushUrl() async {
    final url = await _secure.read(key: _kFreshPushUrl);
    if (url != null) {
      await _secure.delete(key: _kFreshPushUrl);
    }
    return url;
  }
}
