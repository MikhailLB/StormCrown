import 'package:flutter/material.dart';

// Warms the image cache with every arcade-side asset so navigation
// from HeraldStage → OlympusMenu / RuneArena doesn't stutter.
//
// Called from HeraldStage in the organic branch after we know the
// backend won't send a URL.  Failing to warm any single asset is
// harmless — decoding will happen at first paint instead.

const List<String> _arcadeAssets = <String>[
  'assets/Game_Name.webp',
  'assets/bg1_asset.jpg',
  'assets/bg2_asset.jpg',
  'assets/bg3_asset.jpg',
  'assets/platform_asset.webp',
  'assets/active_run_asset.webp',
  'assets/inactive_run_asset.webp',
  'assets/golden_crown_asset.webp',
  'assets/divine_lightning_rune_asset.webp',
  'assets/blue_crystal_asset.webp',
];

Future<void> warmArcadeCache(BuildContext context) async {
  for (final path in _arcadeAssets) {
    try {
      await precacheImage(AssetImage(path), context);
    } catch (_) {
      // A missing asset should not block boot — just move on.
    }
  }
}
