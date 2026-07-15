import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'menu_screen.dart';
import 'no_internet_screen.dart';

class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key});

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen>
    with TickerProviderStateMixin {
  late final AnimationController _progressController;
  late final AnimationController _dotsController;

  bool _hasInternet = true;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _dotsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    _boot();
  }

  Future<void> _boot() async {
    _progressController.animateTo(0.9,
        curve: Curves.easeInOutCubic,
        duration: const Duration(milliseconds: 2200));

    final results = await Future.wait<Object?>([
      Connectivity().checkConnectivity(),
      Future<void>.delayed(const Duration(milliseconds: 2200)),
    ]);

    final connectivity = results[0] as List<ConnectivityResult>;

    final online = connectivity.any((c) =>
        c == ConnectivityResult.mobile ||
        c == ConnectivityResult.wifi ||
        c == ConnectivityResult.ethernet ||
        c == ConnectivityResult.vpn);

    _hasInternet = online;

    if (!mounted) return;

    await _progressController.animateTo(1.0,
        curve: Curves.easeOut,
        duration: const Duration(milliseconds: 350));

    await Future<void>.delayed(const Duration(milliseconds: 120));

    if (!mounted) return;

    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);

    if (!mounted) return;

    if (!_hasInternet) {
      Navigator.of(context).pushReplacement(
        _fadeRoute(const NoInternetScreen()),
      );
      return;
    }

    Navigator.of(context).pushReplacement(_fadeRoute(const MenuScreen()));
  }

  PageRouteBuilder _fadeRoute(Widget page) {
    return PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(opacity: animation, child: child);
      },
    );
  }

  @override
  void dispose() {
    _progressController.dispose();
    _dotsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.deepNight,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isPortrait = constraints.maxHeight >= constraints.maxWidth;
          final bg = isPortrait
              ? 'assets/Vertical_Loading_Screen.webp'
              : 'assets/Horizontal_Loading_Screen.webp';
          return Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(bg, fit: BoxFit.cover),
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.transparent,
                      Color(0xAA05122E),
                    ],
                    stops: [0.0, 0.55, 1.0],
                  ),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: isPortrait ? 32 : 64,
                    vertical: 24,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      _buildLoadingText(),
                      const SizedBox(height: 18),
                      _buildProgressBar(),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLoadingText() {
    return AnimatedBuilder(
      animation: _dotsController,
      builder: (context, _) {
        final phase = (_dotsController.value * 4).floor() % 4;
        final dots = '.' * phase;
        return SizedBox(
          height: 34,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(
                'Loading$dots',
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: 3,
                  shadows: [
                    Shadow(
                        color: Color(0xFF0033AA),
                        blurRadius: 12,
                        offset: Offset(0, 2)),
                    Shadow(
                        color: Color(0xFF001A66),
                        blurRadius: 22,
                        offset: Offset(0, 0)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildProgressBar() {
    return AnimatedBuilder(
      animation: _progressController,
      builder: (context, _) {
        final value = _progressController.value;
        return Container(
          height: 18,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: const Color(0xAA05122E),
            border: Border.all(
              color: AppColors.gold,
              width: 2,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: value.clamp(0.0, 1.0),
                heightFactor: 1.0,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF64B5F6),
                        Color(0xFF1E88E5),
                        Color(0xFF29B6F6),
                        Color(0xFFFFFFFF),
                      ],
                      stops: [0.0, 0.4, 0.75, 1.0],
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0xCC29B6F6),
                        blurRadius: 14,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
