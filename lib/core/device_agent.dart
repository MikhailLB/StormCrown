// Outbound HTTP surface: an http.BaseClient that decorates every
// request with a real-device User-Agent.  The same UA string is
// exposed to the WebView (setUserAgent) so backend fingerprinting
// stays consistent between the config POST and the browser session.
//
// Per gray_user_agent guidance (Zeus / Magma themed titles), we
// append `appid/<bundleId>` and `appname/<AppName>` after the
// browser fragment.

import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:http/http.dart' as http;

import '../secure/cipher.dart';
import '../setup/runner_config.dart';

// Encoded Chrome major-version fragment (`149.0.7827.163`).
const List<int> _chromeTag = <int>[
  0xb7, 0x45, 0x38, 0x2a, 0xc8, 0x18, 0xe6, 0x2e,
  0xb8, 0xd5, 0x4f, 0x2b, 0xd6, 0xd5,
];

// Encoded WebKit fragment (`537.36`).
const List<int> _webkitTag = <int>[
  0xb3, 0x42, 0x36, 0x2a, 0xcb, 0x00,
];

String _chromeFragment() {
  final decoded = reveal(_chromeTag);
  return decoded.isEmpty ? '149.0.7827.163' : decoded;
}

String _webkitFragment() {
  final decoded = reveal(_webkitTag);
  return decoded.isEmpty ? '537.36' : decoded;
}

// Fallback Android release used only if the device reports a blank
// or unparseable value.  Real devices with a valid `release` string
// (e.g. "15", "15.1", "16") pass straight through — we always
// advertise the actual OS version.
const String _androidReleaseFallback = '15';

String _resolveAndroidRelease(String rawRelease) {
  final trimmed = rawRelease.trim();
  if (trimmed.isEmpty) return _androidReleaseFallback;
  // Some vendors decorate the release string with build tags
  // ("15QPR2", "14.0.1").  Grab the leading numeric prefix so the UA
  // reads cleanly ("Android 15" rather than "Android 15QPR2") while
  // still reflecting whatever major version the device actually runs.
  final buf = StringBuffer();
  for (final rune in trimmed.runes) {
    final ch = String.fromCharCode(rune);
    if (int.tryParse(ch) == null) break;
    buf.write(ch);
  }
  final numeric = buf.toString();
  return numeric.isEmpty ? _androidReleaseFallback : numeric;
}

class DeviceAgentClient extends http.BaseClient {
  DeviceAgentClient._(this._delegate, this._userAgent);

  final http.Client _delegate;
  final String _userAgent;

  static Future<DeviceAgentClient> forge() async {
    final ua = await _composeUserAgent();
    return DeviceAgentClient._(http.Client(), ua);
  }

  String get userAgent => _userAgent;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.putIfAbsent('User-Agent', () => _userAgent);
    return _delegate.send(request);
  }

  @override
  void close() {
    _delegate.close();
    super.close();
  }
}

Future<String> _composeUserAgent() async {
  final chrome = _chromeFragment();
  final webkit = _webkitFragment();
  final suffix = 'appid/${RunnerConfig.appBundle} '
      'appname/${RunnerConfig.uaAppName}';

  try {
    final probe = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final info = await probe.androidInfo;
      final release = _resolveAndroidRelease(info.version.release);
      final brand = info.brand.isNotEmpty ? info.brand : 'Google';
      final model = info.model.isNotEmpty ? info.model : 'Pixel';
      final build = info.display.isNotEmpty ? info.display : info.id;
      return 'Mozilla/5.0 (Linux; Android $release; $brand $model Build/$build) '
          'AppleWebKit/$webkit (KHTML, like Gecko) '
          'Chrome/$chrome Mobile Safari/$webkit '
          '$suffix';
    }
    // iOS (not shipped currently — kept for future parity).
    final ios = await probe.iosInfo;
    final rawVer = ios.systemVersion.replaceAll('.', '_');
    return 'Mozilla/5.0 (iPhone; CPU iPhone OS $rawVer like Mac OS X) '
        'AppleWebKit/$webkit (KHTML, like Gecko) '
        'Version/${ios.systemVersion} Mobile/15E148 Safari/$webkit '
        '$suffix';
  } catch (_) {
    return 'Mozilla/5.0 (Linux; Android 14; Google Pixel 8) '
        'AppleWebKit/$webkit (KHTML, like Gecko) '
        'Chrome/$chrome Mobile Safari/$webkit '
        '$suffix';
  }
}

/// Global handle — initialised once in `main()` before `runApp` and
/// consumed by every service that needs an HTTP client or a UA string.
late DeviceAgentClient wire;
