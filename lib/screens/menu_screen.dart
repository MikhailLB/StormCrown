import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme.dart';
import '../widgets/olympian_button.dart';
import 'game_screen.dart';
import 'webview_screen.dart';

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  int _bestScore = 0;
  int _bestLevel = 0;
  int _bestChain = 0;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _bestScore = prefs.getInt('best_score') ?? 0;
      _bestLevel = prefs.getInt('best_level') ?? 0;
      _bestChain = prefs.getInt('best_chain') ?? 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.deepNight,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/bg1_asset.jpg', fit: BoxFit.cover),
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x33000000), Color(0xCC05122E)],
                stops: [0.4, 1.0],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Expanded(
                    flex: 5,
                    child: Center(
                      child: Image.asset(
                        'assets/Game_Name.webp',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  _buildStatsCard(),
                  const SizedBox(height: 24),
                  OlympianButton(
                    label: 'Play',
                    icon: Icons.play_arrow_rounded,
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const GameScreen()),
                      );
                      _loadStats();
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: SecondaryOlympianButton(
                          label: 'Privacy',
                          icon: Icons.privacy_tip_outlined,
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const WebViewScreen(
                                  title: 'Privacy Policy',
                                  url:
                                      'https://stormcrownn.com/privacy-policy.html',
                                  forceBlackOnWhite: true,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SecondaryOlympianButton(
                          label: 'Support',
                          icon: Icons.support_agent_rounded,
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const WebViewScreen(
                                  title: 'Support',
                                  url: 'https://stormcrownn.com/support.html',
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF0B1B3A).withValues(alpha: 0.7),
            const Color(0xFF1E88E5).withValues(alpha: 0.4),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.85), width: 2),
        boxShadow: const [
          BoxShadow(
              color: Color(0x66001A66),
              blurRadius: 20,
              offset: Offset(0, 8)),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _StatItem(
            label: 'BEST',
            value: '$_bestScore',
            iconAsset: 'assets/golden_crown_asset.webp',
          ),
          _divider(),
          _StatItem(
            label: 'LEVEL',
            value: '$_bestLevel',
            iconAsset: 'assets/divine_lightning_rune_asset.webp',
          ),
          _divider(),
          _StatItem(
            label: 'CHAIN',
            value: '$_bestChain',
            iconAsset: 'assets/blue_crystal_asset.webp',
          ),
        ],
      ),
    );
  }

  Widget _divider() {
    return Container(
      width: 1.2,
      height: 42,
      color: AppColors.gold.withValues(alpha: 0.5),
    );
  }
}

class _StatItem extends StatelessWidget {
  const _StatItem({
    required this.label,
    required this.value,
    required this.iconAsset,
  });

  final String label;
  final String value;
  final String iconAsset;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 34,
          child: Image.asset(iconAsset, fit: BoxFit.contain),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            letterSpacing: 1.2,
            shadows: [
              Shadow(
                  color: Color(0xFF001A66),
                  blurRadius: 8,
                  offset: Offset(0, 2)),
            ],
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: AppColors.ivory,
            letterSpacing: 1.6,
          ),
        ),
      ],
    );
  }
}
