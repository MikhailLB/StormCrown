// Response envelope from the config endpoint.
//
// Contract (see backend docs):
//     Show WebView: { "ok": true,  "url": "...", "expires": <unix> }
//     Show arcade:  { "ok": false, "message": "organic" }
//     Any other shape or non-200 status → treat as "server said no".

class GatewayVerdict {
  const GatewayVerdict({
    required this.accepted,
    this.landingUrl,
    this.expiresAtSeconds,
    this.reason,
  });

  final bool accepted;
  final String? landingUrl;
  final int? expiresAtSeconds;
  final String? reason;

  factory GatewayVerdict.fromMap(Map<String, dynamic> payload) {
    return GatewayVerdict(
      accepted: payload['ok'] as bool? ?? false,
      landingUrl: payload['url'] as String?,
      expiresAtSeconds: payload['expires'] as int?,
      reason: payload['message'] as String?,
    );
  }

  factory GatewayVerdict.rejected(String reason) =>
      GatewayVerdict(accepted: false, reason: reason);

  bool get hasLanding =>
      accepted && landingUrl != null && landingUrl!.isNotEmpty;
}
