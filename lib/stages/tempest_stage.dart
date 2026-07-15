import 'package:flutter/material.dart';

import '../core/storm_lens.dart';

/// "Tempest" — the screen shown when Storm Crown loses its link to the
/// outside world.  Full-bleed art background, single Retry pill at the
/// bottom.  Orientation-aware; the arcade uses the same widget for both
/// first-launch offline and connectivity drops mid-portal.
class TempestStage extends StatefulWidget {
  const TempestStage({
    super.key,
    required this.resumeBuilder,
  });

  /// Builder invoked when the user taps Retry.  Whatever this returns
  /// becomes the next route — the stage does not know or care whether
  /// the caller wanted to re-run herald or reload the WebView.
  final WidgetBuilder resumeBuilder;

  @override
  State<TempestStage> createState() => _TempestStageState();
}

class _TempestStageState extends State<TempestStage>
    with SingleTickerProviderStateMixin {
  bool _retrying = false;
  late AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
    StormLens.screen('offline');
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _onRetry() async {
    if (_retrying) return;
    StormLens.event('offline_retry');
    setState(() => _retrying = true);
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: widget.resumeBuilder),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final landscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final bg = landscape
        ? 'assets/tempest/horizontal_offline.webp'
        : 'assets/tempest/vertical_offline.webp';

    return Scaffold(
      backgroundColor: Colors.black,
      body: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(bg, fit: BoxFit.cover),
            Positioned(
              // Landscape uses a much tighter horizontal inset so the
              // retry pill sits inside the width of the offline plaque
              // painted on the background art.  Portrait keeps the
              // roomy 12% inset so the button spans most of the width.
              left: size.width * (landscape ? 0.32 : 0.12),
              right: size.width * (landscape ? 0.32 : 0.12),
              bottom: landscape ? size.height * 0.10 : size.height * 0.09,
              child: _RetryPill(
                pulse: _pulse,
                retrying: _retrying,
                compact: landscape,
                onTap: _onRetry,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RetryPill extends StatelessWidget {
  const _RetryPill({
    required this.pulse,
    required this.retrying,
    required this.compact,
    required this.onTap,
  });

  final AnimationController pulse;
  final bool retrying;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Landscape gets a shorter pill (same left/right footprint, less
    // vertical bulk).  Everything else — gradient, glow, typography —
    // is proportionally trimmed to keep the button visually balanced.
    final double height = compact ? 40 : 58;
    final double radius = compact ? 20 : 28;
    final double labelSize = compact ? 14 : 18;
    final double spinner = compact ? 16 : 20;
    final double labelSpacing = compact ? 1.6 : 2.5;

    return AnimatedBuilder(
      animation: pulse,
      builder: (context, _) {
        final glow = 0.35 + (pulse.value * 0.35);
        return GestureDetector(
          onTap: retrying ? null : onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            height: height,
            decoration: BoxDecoration(
              gradient: retrying
                  ? const LinearGradient(colors: [
                      Color(0xFF3E4C7A),
                      Color(0xFF1F2A4D),
                    ])
                  : const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF43A2FF),
                        Color(0xFF0F49B7),
                      ],
                    ),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.85),
                width: compact ? 1.4 : 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF43A2FF).withValues(alpha: glow),
                  blurRadius: compact ? 16 : 22,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Center(
              child: retrying
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: spinner,
                          height: spinner,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2.5,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        ),
                        SizedBox(width: compact ? 8 : 12),
                        Text(
                          'Reconnecting…',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: compact ? 13 : 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ],
                    )
                  : Text(
                      'Try Again',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: labelSize,
                        fontWeight: FontWeight.w900,
                        letterSpacing: labelSpacing,
                        shadows: const [
                          Shadow(
                            color: Color(0x88001A66),
                            blurRadius: 8,
                            offset: Offset(0, 3),
                          ),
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
