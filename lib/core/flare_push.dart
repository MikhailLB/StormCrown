// Push notification pipeline: FCM + local notification display.
//
// The push URL flow follows the gray-flow contract, but with an extra
// sanitiser layer described in gray_part_pitfalls §12:
//
//   * Backends put deep-link URLs under several possible keys.  We
//     walk a fixed alias list (`url`, `link`, `landing_page`,
//     `deep_link_value`) instead of hard-coding a single key.
//   * Anything that is not `http(s)://…` with an authority is silently
//     dropped.  Common offenders: `deep_link_test`, `custom://foo`,
//     bare `stormcrownn.com` without scheme.
//   * Cold-tap URLs go into the vault (persist across process death).
//   * Warm-tap URLs fire the fresh-link callback (never persisted; the
//     next natural launch resumes normal routing).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'device_agent.dart';
import 'vault_store.dart';

// ── URL hygiene helpers ─────────────────────────────────────────────

/// Normalises a raw string into a real navigable URL, or null if the
/// input isn't safe to feed into the WebView.  Rejects non-http(s)
/// schemes and empty-authority URIs.
Uri? sanitisePushUrl(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final parsed = Uri.tryParse(trimmed);
  if (parsed == null) return null;
  if (parsed.scheme != 'http' && parsed.scheme != 'https') return null;
  if (!parsed.hasAuthority) return null;
  return parsed;
}

const List<String> _linkAliases = <String>[
  'url',
  'link',
  'landing_page',
  'deep_link_value',
];

String? _pickLink(Map<String, dynamic> data) {
  for (final key in _linkAliases) {
    final v = data[key];
    if (v is! String) continue;
    final u = sanitisePushUrl(v);
    if (u != null) return u.toString();
  }
  return null;
}

@pragma('vm:entry-point')
Future<void> _backgroundIsolate(RemoteMessage message) async {
  // Firebase requires a top-level handler; we intentionally do nothing
  // here — the tap-through logic runs in onMessageOpenedApp /
  // getInitialMessage once the app is warm again.
}

class FlarePush {
  FlarePush(this._vault);

  final VaultStore _vault;

  static const _channelId = 'storm_channel_v1';
  static const _channelName = 'Storm Crown Messages';

  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  FirebaseMessaging? _fcm;
  String? _token;

  /// True once the local-notification plugin is initialised.  Local
  /// notifications only need `Firebase.initializeApp()` for the FCM
  /// side; the plugin itself does not, so we keep the two boot bits
  /// separate.  If ignite() fails mid-way (usually: cold-launched with
  /// no network so Firebase.initializeApp() times out) the local
  /// plugin can still be primed and future retries only rewire the
  /// FCM parts.
  bool _localBooted = false;

  /// Marks FCM as fully booted (initialise → token → subscribe →
  /// initial-message drained).  A partial boot leaves this at false
  /// so `retryIgniteIfNeeded()` can pick up where we bailed.
  bool _fcmBooted = false;

  Completer<void>? _inFlight;

  /// Called by PortalStage when the app is warm and it wants to react
  /// to a push tap live (load the URL into its current WebView).
  void Function(String url)? onFreshLink;

  /// Called when FCM rotates the device token.  Used by HeraldStage to
  /// re-POST the config request with the fresh token.
  void Function(String newToken)? onTokenRotated;

  String? get token => _token;

  /// True when the full FCM subscription chain is live.  When false,
  /// callers (e.g. connectivity restore in `PortalStage`) should
  /// invoke [retryIgniteIfNeeded] so an offline cold-boot doesn't
  /// permanently kill notifications for the session.
  bool get isFullyBooted => _fcmBooted;

  Future<void> ignite() async {
    // Reentrant guard: if a boot attempt is already in flight, await
    // it instead of starting a second one.  Two parallel ignites lead
    // to duplicate onMessage subscriptions and duplicate local
    // notifications.
    if (_inFlight != null) return _inFlight!.future;
    if (_fcmBooted) return;

    final completer = Completer<void>();
    _inFlight = completer;
    try {
      await _localBoot();
      await _fcmBoot();
    } catch (e) {
      // Firebase not configured yet, or offline during cold boot —
      // silently degrade so the arcade still works.  Callers can call
      // [retryIgniteIfNeeded] to re-attempt once conditions improve.
      if (kDebugMode) debugPrint('[FlarePush] init skipped: $e');
    } finally {
      _inFlight = null;
      completer.complete();
    }
  }

  /// Re-attempt boot when the app comes back online.  A no-op if the
  /// SDK is already fully booted.  Safe to call from any lifecycle
  /// event / connectivity listener.
  Future<void> retryIgniteIfNeeded() async {
    if (_fcmBooted) return;
    await ignite();
  }

  Future<void> _localBoot() async {
    if (_localBooted) return;
    await _bootLocalPlugin();
    _localBooted = true;
  }

  Future<void> _fcmBoot() async {
    if (_fcmBooted) return;
    await Firebase.initializeApp();
    _fcm = FirebaseMessaging.instance;
    FirebaseMessaging.onBackgroundMessage(_backgroundIsolate);

    _token = await _fcm!.getToken();
    _fcm!.onTokenRefresh.listen((next) {
      _token = next;
      onTokenRotated?.call(next);
    });

    FirebaseMessaging.onMessage.listen(_handleForeground);
    FirebaseMessaging.onMessageOpenedApp.listen(_handleWarmResume);

    final initial = await _fcm!.getInitialMessage();
    if (initial != null) {
      await _handleColdStart(initial);
    }

    _fcmBooted = true;
  }

  Future<void> _bootLocalPlugin() async {
    const androidInit = AndroidInitializationSettings('@drawable/ic_notification');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _local.initialize(
      const InitializationSettings(android: androidInit, iOS: iosInit),
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == null) return;
        try {
          final data = jsonDecode(response.payload!) as Map<String, dynamic>;
          final url = _pickLink(data);
          if (url != null) onFreshLink?.call(url);
        } catch (_) {}
      },
    );

    if (Platform.isAndroid) {
      final androidPlugin = _local
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: 'Storm Crown push notifications',
          importance: Importance.high,
        ),
      );
    }
  }

  /// Prompts the OS-level permission dialog.  Returns true on grant.
  /// Persists an "OS denied" flag so we don't re-render the promo
  /// screen once the OS has permanently blocked us.
  Future<bool> requestPermission() async {
    if (_fcm == null) return false;
    final settings = await _fcm!.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    final granted = settings.authorizationStatus ==
            AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
    await _vault.setPromptGranted(granted);
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      await _vault.markPromptOsDenied();
    }
    return granted;
  }

  Future<void> _handleForeground(RemoteMessage message) async {
    final n = message.notification;
    if (n == null) return;
    if (!Platform.isAndroid) return;

    AndroidNotificationDetails? details;
    final imageUrl = n.android?.imageUrl;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      final bytes = await _tryFetchImage(imageUrl);
      if (bytes != null) {
        details = AndroidNotificationDetails(
          _channelId,
          _channelName,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@drawable/ic_notification',
          styleInformation: BigPictureStyleInformation(
            ByteArrayAndroidBitmap(bytes),
            largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
          ),
        );
      }
    }
    details ??= const AndroidNotificationDetails(
      _channelId,
      _channelName,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@drawable/ic_notification',
    );

    final payload =
        message.data.isEmpty ? null : jsonEncode(message.data);

    await _local.show(
      n.hashCode,
      n.title,
      n.body,
      NotificationDetails(android: details),
      payload: payload,
    );
  }

  void _handleWarmResume(RemoteMessage message) {
    final url = _pickLink(Map<String, dynamic>.from(message.data));
    if (url != null) onFreshLink?.call(url);
  }

  Future<void> _handleColdStart(RemoteMessage message) async {
    final url = _pickLink(Map<String, dynamic>.from(message.data));
    if (url != null) await _vault.stashFreshPushUrl(url);
  }

  Future<Uint8List?> _tryFetchImage(String url) async {
    try {
      final resp = await wire
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) return resp.bodyBytes;
    } catch (_) {}
    return null;
  }
}
