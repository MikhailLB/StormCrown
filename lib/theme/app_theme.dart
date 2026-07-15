import 'package:flutter/material.dart';

class AppColors {
  static const Color deepNight = Color(0xFF0B1B3A);
  static const Color royalBlue = Color(0xFF1E88E5);
  static const Color electricBlue = Color(0xFF29B6F6);
  static const Color skyBlue = Color(0xFF64B5F6);
  static const Color gold = Color(0xFFFFC107);
  static const Color deepGold = Color(0xFFE0A800);
  static const Color ivory = Color(0xFFFFF8E1);
  static const Color marbleWhite = Color(0xFFF5F5F5);
}

class AppTextStyles {
  static const TextStyle titleXL = TextStyle(
    fontSize: 44,
    fontWeight: FontWeight.w900,
    color: Colors.white,
    letterSpacing: 4,
    shadows: [
      Shadow(color: Color(0xFF0033AA), blurRadius: 18, offset: Offset(0, 4)),
    ],
  );

  static const TextStyle heading = TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w800,
    color: Colors.white,
    letterSpacing: 2,
    shadows: [
      Shadow(color: Color(0xFF001A66), blurRadius: 10, offset: Offset(0, 2)),
    ],
  );

  static const TextStyle body = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    color: Colors.white,
    letterSpacing: 0.6,
  );

  static const TextStyle button = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w800,
    color: Colors.white,
    letterSpacing: 2,
    shadows: [
      Shadow(color: Color(0xFF001A66), blurRadius: 6, offset: Offset(0, 2)),
    ],
  );
}
