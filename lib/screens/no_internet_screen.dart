import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/olympian_button.dart';
import 'menu_screen.dart';

class NoInternetScreen extends StatefulWidget {
  const NoInternetScreen({super.key});

  @override
  State<NoInternetScreen> createState() => _NoInternetScreenState();
}

class _NoInternetScreenState extends State<NoInternetScreen> {
  bool _checking = false;

  Future<void> _retry() async {
    if (_checking) return;
    setState(() => _checking = true);
    final connectivity = await Connectivity().checkConnectivity();
    final online = connectivity.any((c) =>
        c == ConnectivityResult.mobile ||
        c == ConnectivityResult.wifi ||
        c == ConnectivityResult.ethernet ||
        c == ConnectivityResult.vpn);
    if (!mounted) return;
    if (!online) {
      setState(() => _checking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Still no connection. Please check your network.'),
          backgroundColor: Color(0xCC05122E),
        ),
      );
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MenuScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.deepNight,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isPortrait = constraints.maxHeight >= constraints.maxWidth;
          final bg = isPortrait
              ? 'assets/Vertical_Nowifi_Screen.webp'
              : 'assets/Horizontal_Nowifi_Screen.webp';
          return Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(bg, fit: BoxFit.cover),
              SafeArea(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: isPortrait ? 48 : 24,
                      left: 32,
                      right: 32,
                    ),
                    child: OlympianButton(
                      label: _checking ? 'Checking...' : 'Try Again',
                      icon: Icons.refresh_rounded,
                      onPressed: _checking ? null : _retry,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
