// POSTs the attribution payload to the config endpoint and returns
// the backend's routing verdict.
//
// Behaviour matrix:
//   HTTP 200 + ok=true + url  → cache url/expires, return live.
//   HTTP 200 + ok=false        → return rejected, caller seals arcade.
//   Non-200 / timeout          → return rejected with error message,
//                                caller falls back to previously
//                                cached URL if one exists.
//   Endpoint empty             → return rejected immediately.

import 'dart:convert';

import '../dto/gateway_verdict.dart';
import '../setup/runner_config.dart';
import 'device_agent.dart';
import 'vault_store.dart';

class PortalGateway {
  PortalGateway(this._vault);

  final VaultStore _vault;

  static const _timeout = Duration(seconds: 15);
  static const _jsonHeaders = <String, String>{
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  Future<GatewayVerdict> resolve(Map<String, dynamic> body) async {
    final endpoint = RunnerConfig.portalEndpoint;
    if (endpoint.isEmpty) {
      return GatewayVerdict.rejected('endpoint-empty');
    }

    try {
      final response = await wire
          .post(Uri.parse(endpoint), headers: _jsonHeaders, body: jsonEncode(body))
          .timeout(_timeout);

      if (response.statusCode != 200) {
        return GatewayVerdict.rejected('http-${response.statusCode}');
      }

      final Map<String, dynamic> map =
          jsonDecode(response.body) as Map<String, dynamic>;
      final verdict = GatewayVerdict.fromMap(map);

      if (verdict.hasLanding) {
        await _vault.writeLandingUrl(verdict.landingUrl!);
        if (verdict.expiresAtSeconds != null) {
          await _vault.writeLandingExpires(verdict.expiresAtSeconds!);
        }
      }
      return verdict;
    } catch (e) {
      return GatewayVerdict.rejected(e.toString());
    }
  }

  Future<String?> readCachedLanding() => _vault.readLandingUrl();
}
