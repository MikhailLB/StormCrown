import 'package:flutter/material.dart';

import '../core/flare_push.dart';
import '../core/link_sensor.dart';
import '../core/storm_lens.dart';
import '../core/vault_store.dart';
import '../setup/runner_config.dart';
import 'portal_stage.dart' deferred as portal;

/// "Spark Prompt" — one-shot promo asking the user for the notification
/// permission before we drop them into the portal.  Full-bleed
/// orientation-aware background art with two identically styled
/// action pills (Accept + Skip), both wearing the same storm-blue
/// gradient so they read as a matched pair.
///
/// Landscape shrinks the entire button stack: narrower horizontal
/// footprint, less vertical padding, tighter typography.
class SparkPromptStage extends StatefulWidget {
  const SparkPromptStage({
    super.key,
    required this.vault,
    required this.push,
    required this.sensor,
    required this.landingUrl,
  });

  final VaultStore vault;
  final FlarePush push;
  final LinkSensor sensor;
  final String landingUrl;

  @override
  State<SparkPromptStage> createState() => _SparkPromptStageState();
}

class _SparkPromptStageState extends State<SparkPromptStage>
    with SingleTickerProviderStateMixin {
  late AnimationController _hover;

  @override
  void initState() {
    super.initState();
    _hover = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    StormLens.screen('push_invite');
  }

  @override
  void dispose() {
    _hover.dispose();
    super.dispose();
  }

  Future<void> _handleAccept() async {
    StormLens.event('push_invite_accept');
    final granted = await widget.push.requestPermission();
    StormLens.tag('notif_permission', granted ? 'granted' : 'denied');
    StormLens.event(granted ? 'push_granted' : 'push_denied');
    if (!granted) {
      final until = DateTime.now().millisecondsSinceEpoch ~/ 1000 +
          RunnerConfig.promptCooldownSeconds;
      await widget.vault.writePromptSkipUntil(until);
    }
    _leaveToPortal();
  }

  Future<void> _handleSkip() async {
    StormLens.event('push_invite_skip');
    StormLens.tag('notif_permission', 'skipped');
    final until = DateTime.now().millisecondsSinceEpoch ~/ 1000 +
        RunnerConfig.promptCooldownSeconds;
    await widget.vault.writePromptSkipUntil(until);
    _leaveToPortal();
  }

  Future<void> _leaveToPortal() async {
    if (!mounted) return;
    await portal.loadLibrary();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => portal.PortalStage(
          landingUrl: widget.landingUrl,
          vault: widget.vault,
          push: widget.push,
          sensor: widget.sensor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final landscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final bg = landscape
        ? 'assets/portal/horizontal_prompt.webp'
        : 'assets/portal/vertical_prompt.webp';

    // Landscape: shrink the whole action column and drop it lower on
    // the screen so it sits right above the bottom edge of the
    // background plaque.
    final sideInset = landscape ? 0.38 : 0.09;
    final bottomInset = landscape ? size.height * 0.025 : size.height * 0.075;
    final gap = landscape ? 6.0 : 14.0;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SizedBox(
        width: size.width,
        height: size.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(bg, fit: BoxFit.cover),
            Positioned(
              left: size.width * sideInset,
              right: size.width * sideInset,
              bottom: bottomInset,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _StormPill(
                    label: 'Accept',
                    icon: Icons.bolt_rounded,
                    compact: landscape,
                    hover: _hover,
                    onTap: _handleAccept,
                  ),
                  SizedBox(height: gap),
                  _StormPill(
                    label: 'Skip',
                    icon: Icons.skip_next_rounded,
                    compact: landscape,
                    hover: _hover,
                    onTap: _handleSkip,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Storm-blue gradient pill — shared by Accept and Skip so both
/// buttons match exactly in size, colour, and press animation.
class _StormPill extends StatefulWidget {
  const _StormPill({
    required this.label,
    required this.icon,
    required this.compact,
    required this.hover,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool compact;
  final AnimationController hover;
  final VoidCallback onTap;

  @override
  State<_StormPill> createState() => _StormPillState();
}

class _StormPillState extends State<_StormPill> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final verticalPad = widget.compact ? 8.0 : 16.0;
    final iconSize = widget.compact ? 17.0 : 26.0;
    final fontSize = widget.compact ? 14.0 : 21.0;
    final radius = widget.compact ? 14.0 : 20.0;

    return AnimatedBuilder(
      animation: widget.hover,
      builder: (context, _) {
        final glow = 0.4 + (widget.hover.value * 0.5);
        return GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.96 : 1.0,
            duration: const Duration(milliseconds: 90),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(vertical: verticalPad),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: _pressed
                      ? const [
                          Color(0xFF365EBF),
                          Color(0xFF0A1F5E),
                        ]
                      : const [
                          Color(0xFF62A0FF),
                          Color(0xFF0F49B7),
                          Color(0xFF0A1F5E),
                        ],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.85),
                  width: widget.compact ? 1.4 : 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF3D8BFF).withValues(alpha: glow),
                    blurRadius: widget.compact ? 18 : 26,
                    spreadRadius: 1,
                  ),
                  const BoxShadow(
                    color: Color(0x66001A66),
                    blurRadius: 12,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(widget.icon, size: iconSize, color: Colors.white),
                  SizedBox(width: widget.compact ? 8 : 10),
                  Text(
                    widget.label,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: fontSize,
                      fontWeight: FontWeight.w900,
                      letterSpacing: widget.compact ? 1.6 : 2.2,
                      shadows: const [
                        Shadow(
                          color: Color(0xAA001A66),
                          blurRadius: 8,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
