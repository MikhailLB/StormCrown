// AppsFlyer facade.
//
// Responsibilities:
//   * Initialise the SDK once, wire every attribution / deep-link
//     callback the app cares about.
//   * Recover from the "false-organic" first-callback (see
//     gray_flow_guide §Organic).
//   * Bridge the late-attribution edge case with GCD polling
//     (gray_part_pitfalls §11) so real paid installs never get
//     mis-routed into the arcade.
//
// The public API deliberately does NOT expose the SDK type — callers
// see only Future<Map<String,dynamic>> and String flags.  That way, if
// AppsFlyer's Dart wrapper renames a symbol in a future major, this
// file is the single place that has to change.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:appsflyer_sdk/appsflyer_sdk.dart';
import 'package:flutter/foundation.dart';

import '../setup/bridge_secrets.dart';
import '../setup/runner_config.dart';
import 'device_agent.dart';

class AttributionBridge {
  AppsflyerSdk? _sdk;

  Map<String, dynamic>? _installPayload;
  Map<String, dynamic>? _deepLinkPayload;
  Map<String, dynamic>? _appOpenPayload;

  final Completer<Map<String, dynamic>> _installGate =
      Completer<Map<String, dynamic>>();
  final Completer<void> _linkGate = Completer<void>();

  bool _booted = false;

  bool get hasInstallPayload =>
      _installPayload != null && _installPayload!.isNotEmpty;

  bool get deepLinkSmellsPaid {
    final d = _deepLinkPayload;
    if (d == null || d.isEmpty) return false;
    bool nonEmpty(String key) {
      final v = d[key];
      return v is String && v.trim().isNotEmpty;
    }

    return nonEmpty('deep_link_value') ||
        nonEmpty('deep_link_sub1') ||
        nonEmpty('shortlink');
  }

  Future<void> ignite() async {
    if (_booted) return;
    _booted = true;

    final devKey = RunnerConfig.bridgeDevKey;
    // Without a dev key we simply never complete the install gate; the
    // splash router times out and drops the user into the arcade.  Not
    // an error state — this is exactly what "no attribution configured"
    // is supposed to look like.
    if (devKey.isEmpty) return;

    final options = AppsFlyerOptions(
      afDevKey: devKey,
      appId: RunnerConfig.iosAppId,
      showDebug: kDebugMode,
      timeToWaitForATTUserAuthorization: 10,
    );

    _sdk = AppsflyerSdk(options);

    _sdk!.onInstallConversionData(_handleInstallData);
    _sdk!.onAppOpenAttribution(_handleAppOpenAttribution);
    _sdk!.onDeepLinking(_handleDeepLinkResult);

    try {
      await _sdk!.initSdk(
        registerConversionDataCallback: true,
        registerOnAppOpenAttributionCallback: true,
        registerOnDeepLinkingCallback: true,
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[AttributionBridge] initSdk failed: $e');
    }
  }

  Future<void> _handleInstallData(dynamic raw) async {
    final Map<String, dynamic> payload = _unwrap(raw);
    if (payload.isEmpty) return;

    if (payload['af_status']?.toString() == 'Organic') {
      // False-organic guard: wait a beat then hit GCD directly.
      await Future.delayed(
          const Duration(seconds: RunnerConfig.organicRegraceSeconds));
      final regraced = await _fetchViaGcd();
      _installPayload = regraced ?? payload;
    } else {
      _installPayload = payload;
    }
    if (!_installGate.isCompleted) _installGate.complete(_installPayload!);
  }

  void _handleAppOpenAttribution(dynamic raw) {
    _appOpenPayload = _unwrap(raw);
  }

  void _handleDeepLinkResult(DeepLinkResult res) {
    final link = res.deepLink;
    if (link != null) {
      final Map<String, dynamic> click =
          Map<String, dynamic>.from(link.clickEvent);
      _deepLinkPayload = click;
    }
    if (!_linkGate.isCompleted) _linkGate.complete();
  }

  Map<String, dynamic> _unwrap(dynamic raw) {
    if (raw is Map) {
      final inner = raw['payload'];
      if (inner is Map) {
        return Map<String, dynamic>.from(inner);
      }
      return Map<String, dynamic>.from(raw);
    }
    return const <String, dynamic>{};
  }

  Future<String?> readUid() async {
    if (_sdk == null) return null;
    try {
      return await _sdk!.getAppsFlyerUID();
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _fetchViaGcd() async {
    final devKey = RunnerConfig.bridgeDevKey;
    if (devKey.isEmpty) return null;

    final uid = await readUid();
    if (uid == null || uid.isEmpty) return null;

    final appId =
        Platform.isIOS ? RunnerConfig.iosAppId : RunnerConfig.appBundle;
    if (appId.isEmpty) return null;

    final uri = buildGcdUri(appId: appId, deviceId: uid);
    if (uri.toString().isEmpty) return null;

    try {
      final response = await wire.get(
        uri,
        headers: {'authorization': 'Bearer $devKey'},
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  /// Waits for onInstallConversionData for up to [ceiling].
  Future<Map<String, dynamic>> awaitInstall({
    Duration ceiling = const Duration(seconds: 25),
  }) {
    return _installGate.future
        .timeout(ceiling, onTimeout: () => <String, dynamic>{});
  }

  /// Waits for the deep link callback for up to [ceiling].
  Future<void> awaitDeepLink({
    Duration ceiling = const Duration(seconds: 5),
  }) async {
    await _linkGate.future.timeout(ceiling, onTimeout: () {});
  }

  /// Late-attribution recovery.
  ///
  /// Called by the splash router only when phase-1 finished without an
  /// install payload but the deep link data smells paid.  Polls GCD in
  /// the background until it either fills the install gate or hits
  /// [budget] seconds — whichever happens first.
  Future<void> pollGcdUntilFilled({
    int budget = RunnerConfig.gcdBudgetSeconds,
    int stepSeconds = 4,
  }) async {
    if (_installGate.isCompleted) return;
    if (RunnerConfig.bridgeDevKey.isEmpty) return;

    final deadline = DateTime.now().add(Duration(seconds: budget));
    while (!_installGate.isCompleted && DateTime.now().isBefore(deadline)) {
      final refreshed = await _fetchViaGcd();
      if (_installGate.isCompleted) return;
      if (refreshed != null) {
        final status = refreshed['af_status']?.toString();
        if (status != null && status.isNotEmpty && status != 'error') {
          _installPayload = refreshed;
          _installGate.complete(refreshed);
          return;
        }
      }
      await Future.delayed(Duration(seconds: stepSeconds));
    }
  }

  /// Assembles the JSON body POSTed to the config endpoint.
  Future<Map<String, dynamic>> composeRequestBody({
    required String locale,
    String? pushToken,
  }) async {
    final body = <String, dynamic>{};

    // 1. Attribution goes in first — every field, as-is.  Backend
    //    depends on the full raw payload.
    if (_installPayload != null) body.addAll(_installPayload!);

    // 2. Deep-link + app-open only backfill missing keys.
    _deepLinkPayload?.forEach((k, v) => body.putIfAbsent(k, () => v));
    _appOpenPayload?.forEach((k, v) => body.putIfAbsent(k, () => v));

    // 3. Device-side identity — always overwrites duplicates.
    body['af_id'] = (await readUid()) ?? '';
    body['bundle_id'] = RunnerConfig.appBundle;
    body['store_id'] = RunnerConfig.storeBundle;
    body['os'] = Platform.isAndroid ? 'Android' : 'iOS';
    body['locale'] = locale;
    if (pushToken != null && pushToken.isNotEmpty) {
      body['push_token'] = pushToken;
    }
    final sender = RunnerConfig.messagingSenderId;
    if (sender.isNotEmpty) body['firebase_project_id'] = sender;

    if (kDebugMode) {
      debugPrint('[AttributionBridge] payload=${jsonEncode(body)}');
    }
    return body;
  }
}
