import 'package:flutter/material.dart';

class RuneButton extends StatelessWidget {
  const RuneButton({
    super.key,
    required this.index,
    required this.size,
    required this.highlighted,
    required this.enabled,
    required this.onTap,
  });

  final int index;
  final double size;
  final bool highlighted;
  final bool enabled;
  final VoidCallback onTap;

  Color get _glowColor {
    const colors = [
      Color(0xFF29B6F6),
      Color(0xFFFFC107),
      Color(0xFFAB47BC),
      Color(0xFF66FF99),
    ];
    return colors[index % colors.length];
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: highlighted
              ? [
                  BoxShadow(
                    color: _glowColor.withValues(alpha: 0.85),
                    blurRadius: 40,
                    spreadRadius: 6,
                  ),
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.6),
                    blurRadius: 20,
                    spreadRadius: 2,
                  ),
                ]
              : [
                  const BoxShadow(
                    color: Color(0x55001A66),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
        ),
        child: AnimatedScale(
          scale: highlighted ? 1.12 : 1.0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          child: Stack(
            alignment: Alignment.center,
            fit: StackFit.expand,
            children: [
              Image.asset(
                highlighted
                    ? 'assets/active_run_asset.webp'
                    : 'assets/inactive_run_asset.webp',
                fit: BoxFit.contain,
              ),
              if (highlighted)
                IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          _glowColor.withValues(alpha: 0.35),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
