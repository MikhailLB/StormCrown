import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../arcade/arcade_precache.dart';
import '../arcade/olympus_menu.dart';
import '../core/attribution_bridge.dart';
import '../core/flare_push.dart';
import '../core/link_sensor.dart';
import '../core/portal_gateway.dart';
import '../core/storm_lens.dart';
import '../core/vault_store.dart';
import '../dto/shell_mode.dart';
import '../theme/app_theme.dart';
import 'portal_stage.dart' deferred as portal;
import 'spark_prompt_stage.dart';
import 'tempest_stage.dart';

/// Herald — the very first screen users see.  Preserves the existing
/// Storm Crown loading art (orientation-aware full-bleed image + gold
/// horizontal progress bar + animated "Loading…" dots) while the
/// gray-flow router decides where to send them:
///   * portal (WebView) → attribution says paid
///   * arcade (menu)   → attribution says organic / config declined
///   * tempest         → no connectivity on cold boot
class HeraldStage extends StatefulWidget {
  const HeraldStage({
    super.key,
    required this.vault,
    required this.sensor,
    required this.bridge,
    required this.gateway,
    required this.push,
  });

  final VaultStore vault;
  final LinkSensor sensor;
  final AttributionBridge bridge;
  final PortalGateway gateway;
  final FlarePush push;

  @override
  State<HeraldStage> createState() => _HeraldStageState();
}

class _HeraldStageState extends State<HeraldStage>
    with TickerProviderStateMixin {
  late final AnimationController _dotsCtrl;
  late final AnimationController _barCtrl;
  late Animation<double> _barValue;
  double _barTarget = 0.05;
  bool _handoffDone = false;

  @override
  void initState() {
    super.initState();
    _dotsCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
    _barCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _barValue = AlwaysStoppedAnimation<double>(_barTarget);

    StormLens.screen('loading');

    WidgetsBinding.instance.addPostFrameCallback((_) => _routeFlow());
  }

  @override
  void dispose() {
    widget.push.onTokenRotated = null;
    _dotsCtrl.dispose();
    _barCtrl.dispose();
    super.dispose();
  }

  void _rampBarTo(double target) {
    if (!mounted) return;
    final clamped = target.clamp(0.0, 1.0);
    setState(() {
      _barValue = Tween<double>(begin: _barTarget, end: clamped).animate(
        CurvedAnimation(parent: _barCtrl, curve: Curves.easeOutCubic),
      );
      _barTarget = clamped;
      _barCtrl
        ..reset()
        ..forward();
    });
  }

  Future<void> _routeFlow() async {
    // Register push token rotation FIRST — attribution can outlast the
    // splash and we want to be able to catch a token rotation any time.
    widget.push.onTokenRotated = _onTokenRotated;

    // Push service init runs FCM.getInitialMessage() which is the
    // only source of the cold-tap URL.  We must let it finish before
    // reading `pluckFreshPushUrl` or we race past the stashed URL and
    // the notification tap silently opens the game instead of the
    // deep link.  Bounded timeout so a stuck Firebase init on a device
    // with no google-services.json can still let the arcade boot.
    try {
      await widget.push
          .ignite()
          .timeout(const Duration(seconds: 4), onTimeout: () async {});
    } catch (_) {}

    _rampBarTo(0.15);

    // Push cold-tap URL takes precedence over EVERYTHING else.
    final coldTap = await widget.vault.pluckFreshPushUrl();
    if (coldTap != null) {
      _rampBarTo(1.0);
      await Future<void>.delayed(const Duration(milliseconds: 260));
      if (!mounted) return;
      StormLens.event('route_push_link');
      // Cold-tap URLs must ALWAYS open — never gate on the notification
      // prompt: a user tapping a push has already consented to the deep
      // link and any pre-portal interstitial would drop them off.
      _toPortal(coldTap, skipPrompt: true);
      return;
    }

    final mode = widget.vault.readShellMode();

    switch (mode) {
      case ShellMode.arcade:
        await _routeArcadeReturning();
        break;
      case ShellMode.live:
        await _routeLiveReturning();
        break;
      case ShellMode.cold:
        await _routeFirstLaunch();
        break;
    }
  }

  Future<void> _routeFirstLaunch() async {
    final online = await widget.sensor.isReachable();
    if (!online) {
      _rampBarTo(1.0);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      _toTempest(firstLaunch: true);
      return;
    }

    _rampBarTo(0.4);
    // Snoozed prompts default here; overwritten below when we enter
    // the invite / native branch.
    StormLens.tag(
      'notif_permission',
      widget.vault.isPromptGranted()
          ? 'granted'
          : widget.vault.isPromptOsDenied()
              ? 'os_denied'
              : 'snoozed',
    );
    await widget.bridge.ignite();

    // Phase 1: race SDK attribution and deep link.
    await Future.wait([
      widget.bridge.awaitInstall(ceiling: const Duration(seconds: 25)),
      widget.bridge.awaitDeepLink(),
    ]);

    // Phase 2: if the SDK hasn't filled the install payload but the
    // deep link looks paid, we hit GCD directly until we get a real
    // status or exhaust the budget.
    if (!widget.bridge.hasInstallPayload && widget.bridge.deepLinkSmellsPaid) {
      _rampBarTo(0.6);
      await Future.any([
        widget.bridge.pollGcdUntilFilled(),
        widget.bridge.awaitInstall(ceiling: const Duration(seconds: 30)),
      ]);
    }

    _rampBarTo(0.75);

    final locale = Platform.localeName.replaceAll('-', '_');
    final body = await widget.bridge.composeRequestBody(
      locale: locale,
      pushToken: widget.push.token,
    );
    _tagAttribution(body);
    final verdict = await widget.gateway.resolve(body);

    if (verdict.hasLanding) {
      await widget.vault.writeShellMode(ShellMode.live);
      _rampBarTo(1.0);
      await Future<void>.delayed(const Duration(milliseconds: 320));
      if (!mounted) return;
      StormLens.tag('run_mode', 'web');
      StormLens.event('route_web');
      _toPortal(verdict.landingUrl!);
      return;
    }

    await widget.vault.writeShellMode(ShellMode.arcade);
    if (!mounted) return;
    await warmArcadeCache(context);
    _rampBarTo(1.0);
    await Future<void>.delayed(const Duration(milliseconds: 320));
    if (!mounted) return;
    StormLens.tag('run_mode', 'native');
    StormLens.event('route_native');
    _toArcade();
  }

  /// Bind the Clarity session to the AppsFlyer id and stash the
  /// attribution fingerprint as tags so the dashboard can slice by
  /// media source / campaign.  Called once per install decision.
  void _tagAttribution(Map<String, dynamic> body) {
    StormLens.identify(
      body['af_id']?.toString(),
      tags: {
        'af_status': body['af_status']?.toString() ?? '',
        'media_source': body['media_source']?.toString() ?? '',
        'campaign': body['campaign']?.toString() ?? '',
        'os': body['os']?.toString() ?? '',
        'locale': body['locale']?.toString() ?? '',
      },
    );
  }

  Future<void> _routeLiveReturning() async {
    final online = await widget.sensor.isReachable();
    if (!online) {
      _rampBarTo(1.0);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      _toTempest(firstLaunch: false);
      return;
    }

    _rampBarTo(0.35);

    final cached = await widget.gateway.readCachedLanding();

    await widget.bridge.ignite();
    await Future.wait([
      widget.bridge.awaitInstall(ceiling: const Duration(seconds: 10)),
      widget.bridge.awaitDeepLink(),
    ]);

    _rampBarTo(0.7);

    final locale = Platform.localeName.replaceAll('-', '_');
    final body = await widget.bridge.composeRequestBody(
      locale: locale,
      pushToken: widget.push.token,
    );
    _tagAttribution(body);
    final verdict = await widget.gateway.resolve(body);

    _rampBarTo(1.0);
    await Future<void>.delayed(const Duration(milliseconds: 260));
    if (!mounted) return;

    if (verdict.hasLanding) {
      StormLens.tag('run_mode', 'web');
      StormLens.event('route_web');
      // Do NOT force skipPrompt here — the vault's cooldown timer
      // (writePromptSkipUntil, honoured by shouldShowPrompt) is the
      // sole authority on when to re-show the notification promo.
      // Skip that logic and a "Skip" tap becomes permanent.
      _toPortal(verdict.landingUrl!);
      return;
    }

    if (cached != null && cached.isNotEmpty) {
      StormLens.tag('run_mode', 'web');
      StormLens.event('route_cached_link');
      _toPortal(cached);
    } else {
      StormLens.event('route_offline');
      _toTempest(firstLaunch: false);
    }
  }

  Future<void> _routeArcadeReturning() async {
    _rampBarTo(0.5);
    await warmArcadeCache(context);
    _rampBarTo(1.0);
    await Future<void>.delayed(const Duration(milliseconds: 380));
    if (!mounted) return;
    StormLens.tag('run_mode', 'native');
    StormLens.event('route_native');
    _toArcade();
  }

  void _onTokenRotated(String next) async {
    final locale = Platform.localeName.replaceAll('-', '_');
    final body = await widget.bridge.composeRequestBody(
      locale: locale,
      pushToken: next,
    );
    // Fire and forget — we don't care about the response here, the
    // backend just updates its push_token record.
    unawaited(widget.gateway.resolve(body));
  }

  Future<void> _toPortal(String url, {bool skipPrompt = false}) async {
    if (_handoffDone) return;
    _handoffDone = true;

    await portal.loadLibrary();
    await portal.primePortalEngine();
    if (!mounted) return;

    final showsPrompt = !skipPrompt && widget.vault.shouldShowPrompt();
    if (showsPrompt) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => SparkPromptStage(
            vault: widget.vault,
            push: widget.push,
            sensor: widget.sensor,
            landingUrl: url,
          ),
        ),
      );
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => portal.PortalStage(
            landingUrl: url,
            vault: widget.vault,
            push: widget.push,
            sensor: widget.sensor,
          ),
        ),
      );
    }
  }

  void _toArcade() {
    if (_handoffDone) return;
    _handoffDone = true;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const OlympusMenu()),
    );
  }

  void _toTempest({required bool firstLaunch}) {
    if (_handoffDone) return;
    _handoffDone = true;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => TempestStage(
          resumeBuilder: (_) => HeraldStage(
            vault: widget.vault,
            sensor: widget.sensor,
            bridge: widget.bridge,
            gateway: widget.gateway,
            push: widget.push,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orientation = MediaQuery.of(context).orientation;
    final bg = orientation == Orientation.landscape
        ? 'assets/Horizontal_Loading_Screen.webp'
        : 'assets/Vertical_Loading_Screen.webp';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.black,
      ),
      child: Scaffold(
        backgroundColor: AppColors.deepNight,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(bg, fit: BoxFit.cover),
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x22000000), Color(0x99000C24)],
                  stops: [0.55, 1.0],
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Spacer(),
                    _LoadingDots(controller: _dotsCtrl),
                    const SizedBox(height: 14),
                    _ProgressRail(barValue: _barValue),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingDots extends StatelessWidget {
  const _LoadingDots({required this.controller});

  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final phase = (controller.value * 4).floor() % 4;
        final dots = List<Widget>.generate(3, (i) {
          final active = i < phase;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: active ? 9 : 6,
              height: active ? 9 : 6,
              decoration: BoxDecoration(
                color: active ? AppColors.gold : AppColors.gold.withValues(alpha: 0.35),
                shape: BoxShape.circle,
                boxShadow: active
                    ? const [
                        BoxShadow(color: Color(0x99FFC107), blurRadius: 8),
                      ]
                    : const [],
              ),
            ),
          );
        });
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'Loading',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                letterSpacing: 2.4,
                shadows: [
                  Shadow(color: Color(0x99001A66), blurRadius: 8, offset: Offset(0, 2)),
                ],
              ),
            ),
            const SizedBox(width: 6),
            ...dots,
          ],
        );
      },
    );
  }
}

class _ProgressRail extends StatelessWidget {
  const _ProgressRail({required this.barValue});

  final Animation<double> barValue;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: barValue,
      builder: (context, _) {
        return Container(
          height: 14,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: AppColors.gold.withValues(alpha: 0.85), width: 1.4),
            boxShadow: const [
              BoxShadow(color: Color(0x66001A66), blurRadius: 10, offset: Offset(0, 4)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: barValue.value,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Color(0xFFFFF176),
                      Color(0xFFFFC107),
                      Color(0xFFE0A800),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(color: Color(0xAAFFC107), blurRadius: 14),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
