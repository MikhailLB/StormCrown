import 'package:clarity_flutter/clarity_flutter.dart';

import '../setup/lens_env.dart';

/// Crash-safe facade over Microsoft Clarity.
///
/// The Clarity SDK gives us native session replay + custom events so we
/// can answer four business questions for every acquired user:
///   1. Which screen did they drop off on?
///   2. Did they even reach the offer site?
///   3. Did they register / log in / deposit?
///   4. Did they allow push notifications?
///
/// Every method here is wrapped in a swallow-all guard.  Clarity is a
/// side channel — if the SDK misbehaves it must NEVER crash the gray
/// flow.  Nothing in the app is allowed to call the raw Clarity API
/// directly; go through this facade.
class StormLens {
  const StormLens._();

  static ClarityConfig get config => ClarityConfig(
        projectId: kLensProjectId,
        // Verbose is helpful while wiring a fresh project id; keep it
        // silent for release traffic.
        logLevel: LogLevel.None,
      );

  /// Bind this session to a stable user id (AppsFlyer `af_id` is the
  /// only value that survives reinstalls).  Empty ids are silently
  /// dropped so we never overwrite an earlier good id with `''`.
  static void identify(String? aid, {Map<String, String> tags = const {}}) {
    if (aid != null && aid.isNotEmpty) {
      _guard(() => Clarity.setCustomUserId(_clip(aid, 255)));
      tag('aid', aid);
    }
    tags.forEach(tag);
  }

  /// Attach a per-screen label AND emit a matching event.  Clarity
  /// keeps the LAST value of a custom tag per session, so mirroring
  /// the screen into `last_screen` gives us drop-off filtering for
  /// free.
  static void screen(String name) {
    screenName(name);
    event('screen_$name');
  }

  static void screenName(String name) => _guard(() {
        Clarity.setCurrentScreenName(_clip(name, 255));
        Clarity.setCustomTag('last_screen', _clip(name, 255));
      });

  static void event(String name) =>
      _guard(() => Clarity.sendCustomEvent(_clip(name, 254)));

  static void tag(String key, String value) {
    if (value.isEmpty) return;
    _guard(() => Clarity.setCustomTag(key, _clip(value, 255)));
  }

  static String _clip(String v, int max) =>
      v.length <= max ? v : v.substring(0, max);

  static void _guard(void Function() body) {
    try {
      body();
    } catch (_) {}
  }
}
