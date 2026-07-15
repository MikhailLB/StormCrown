import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class OlympianButton extends StatefulWidget {
  const OlympianButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.width,
    this.compact = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double? width;
  final bool compact;

  @override
  State<OlympianButton> createState() => _OlympianButtonState();
}

class _OlympianButtonState extends State<OlympianButton>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return SizedBox(
      width: widget.width ?? double.infinity,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTap: enabled ? widget.onPressed : null,
        child: AnimatedScale(
          scale: _pressed ? 0.96 : 1.0,
          duration: const Duration(milliseconds: 120),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: EdgeInsets.symmetric(
              vertical: widget.compact ? 12 : 16,
              horizontal: 20,
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: enabled
                    ? const [
                        Color(0xFFFFD54F),
                        Color(0xFFFFC107),
                        Color(0xFFE0A800),
                      ]
                    : const [
                        Color(0xFF9E9E9E),
                        Color(0xFF757575),
                        Color(0xFF616161),
                      ],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: enabled ? Colors.white.withValues(alpha: 0.85) : Colors.grey,
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: enabled
                      ? const Color(0x88001A66)
                      : Colors.black26,
                  offset: const Offset(0, 6),
                  blurRadius: 14,
                ),
                if (enabled)
                  const BoxShadow(
                    color: Color(0x66FFC107),
                    blurRadius: 16,
                    spreadRadius: -2,
                  ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon,
                      size: widget.compact ? 22 : 26,
                      color: const Color(0xFF0033AA)),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: widget.compact ? 16 : 20,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFF0B1B3A),
                      letterSpacing: 1.5,
                      shadows: const [
                        Shadow(
                            color: Color(0x88FFFFFF),
                            blurRadius: 4,
                            offset: Offset(0, 1)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SecondaryOlympianButton extends StatelessWidget {
  const SecondaryOlympianButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          backgroundColor: AppColors.deepNight.withValues(alpha: 0.55),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppColors.gold, width: 1.4),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: AppColors.gold),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
