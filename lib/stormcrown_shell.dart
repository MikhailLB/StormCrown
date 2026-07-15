import 'package:flutter/material.dart';

import 'core/attribution_bridge.dart';
import 'core/flare_push.dart';
import 'core/link_sensor.dart';
import 'core/portal_gateway.dart';
import 'core/vault_store.dart';
import 'stages/herald_stage.dart';

/// Root MaterialApp for Storm Crown.
///
/// Also acts as the shell-level fallback for `onFreshLink` (see
/// gray_part_pitfalls §12).  PortalStage snapshots this handler on
/// mount and restores it on dispose — never nulls it — so warm push
/// taps received after the user leaves the WebView still land
/// somewhere sensible.
class StormCrownShell extends StatefulWidget {
  const StormCrownShell({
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
  State<StormCrownShell> createState() => _StormCrownShellState();
}

class _StormCrownShellState extends State<StormCrownShell> {
  @override
  void initState() {
    super.initState();
    // Shell-level fallback — used when no PortalStage is currently
    // mounted.  We stash the URL so the very next HeraldStage boot
    // picks it up via pluckFreshPushUrl().
    widget.push.onFreshLink ??= _shellSideFreshLink;
  }

  void _shellSideFreshLink(String raw) {
    final sanitised = sanitisePushUrl(raw);
    if (sanitised == null) return;
    widget.vault.stashFreshPushUrl(sanitised.toString());
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Storm Crown',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E88E5),
          brightness: Brightness.dark,
        ),
        fontFamily: 'Roboto',
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF0B1B3A),
      ),
      home: HeraldStage(
        vault: widget.vault,
        sensor: widget.sensor,
        bridge: widget.bridge,
        gateway: widget.gateway,
        push: widget.push,
      ),
    );
  }
}
