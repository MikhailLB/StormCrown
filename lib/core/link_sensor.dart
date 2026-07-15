// Connectivity probe.
//
// Two things this file does differently from the naive template:
//   1. VPN, ethernet, bluetooth and "other" transport results all
//      count as "we have a network".  Without VPN in this whitelist
//      users behind a corporate/family VPN see the No-Internet screen
//      until they disconnect the VPN — gray_part_pitfalls §3-A.
//   2. DNS timeout is 7 s (not 3 s).  On VPN or captive-portal links
//      real name resolution frequently takes 4-5 s and a 3 s cap
//      throws TimeoutException even when the network is genuinely
//      fine.  A true offline case throws SocketException at once, so
//      the larger cap costs us nothing.

import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';

class LinkSensor {
  LinkSensor([Connectivity? plugin]) : _plugin = plugin ?? Connectivity();

  final Connectivity _plugin;

  static const Set<ConnectivityResult> _liveTransports = <ConnectivityResult>{
    ConnectivityResult.wifi,
    ConnectivityResult.mobile,
    ConnectivityResult.ethernet,
    ConnectivityResult.vpn,
    ConnectivityResult.bluetooth,
    ConnectivityResult.other,
  };

  static const List<String> _probeHosts = <String>[
    'clients3.google.com',
    'connectivitycheck.gstatic.com',
    'cloudflare.com',
  ];

  Stream<List<ConnectivityResult>> get statusStream =>
      _plugin.onConnectivityChanged;

  Future<bool> isReachable() async {
    final results = await _plugin.checkConnectivity();
    final hasTransport = results.any(_liveTransports.contains);
    if (!hasTransport) return false;

    for (final host in _probeHosts) {
      try {
        final answer = await InternetAddress.lookup(host)
            .timeout(const Duration(seconds: 7));
        if (answer.isNotEmpty && answer.first.rawAddress.isNotEmpty) {
          return true;
        }
      } on SocketException {
        // hard-fail case, keep trying the next host
      } catch (_) {
        // timeout, keep trying
      }
    }
    return false;
  }
}
