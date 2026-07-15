// Central facade for app-level constants.  Anything hard-coded here is
// intentionally plaintext (nothing sensitive).  Secrets are resolved
// lazily via reveal()-backed helpers in the other setup/ files.
//
// When cloning this template into a new title, three places must be
// touched together:
//   * [appBundle]      — must equal android/app/build.gradle.kts applicationId
//   * [displayName]    — the store name / drawer label / user-agent tag
//   * cipher._saltPhrase — bumps every encoded byte list

import 'bridge_secrets.dart';
import 'portal_endpoint.dart';
import 'public_pages.dart';

class RunnerConfig {
  // Immutable identity ------------------------------------------------------

  static const String appBundle = 'com.stormcrwn.stormcrowngame';
  static const String storeBundle = 'com.stormcrwn.stormcrowngame';

  /// Human-facing app name.  Rendered on the launcher, the FCM push
  /// channel description, and any in-app copy that wants the "brand".
  static const String displayName = 'Storm Crown';

  /// UA-safe token version of [displayName].  User-Agent header values
  /// are broken by whitespace, so `appname/…` must stay a single
  /// token.  We keep this hand-authored (rather than
  /// `displayName.replaceAll(' ', '')`) so a future rename can pick
  /// a distinct token if desired.
  static const String uaAppName = 'StormCrown';

  /// iOS App Store numeric id — unused on Android builds.  Left blank
  /// on purpose so the AppsFlyer SDK ignores it.
  static const String iosAppId = '';

  // Timings ----------------------------------------------------------------

  /// Delay before we re-show the notification prompt after "Skip".
  static const int promptCooldownSeconds = 3 * 24 * 60 * 60;

  /// AppsFlyer sometimes fires onInstallConversionData with
  /// af_status="Organic" for paid installs. We wait this long, then
  /// hit GCD directly to grab the real payload.
  static const int organicRegraceSeconds = 5;

  /// GCD polling deadline used when the SDK callback is late and the
  /// deep link data smells non-organic (see attribution_bridge.dart).
  static const int gcdBudgetSeconds = 90;

  // Endpoints (decoded lazily) ---------------------------------------------

  static String get portalEndpoint => revealPortalEndpoint();
  static String get bridgeDevKey => revealBridgeDevKey();
  static String get messagingSenderId => revealMessagingSenderId();

  // Public URLs (plain — must be human-readable in store listings) ---------

  static String get privacyUrl => publicPrivacyUrl;
  static String get supportUrl => publicSupportUrl;
  static String get siteUrl => publicSiteUrl;
}
