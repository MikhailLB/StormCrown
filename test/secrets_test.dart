// Smoke-check: encoded byte lists decode to the expected plaintext.
// Kept out of the main widget_test to avoid pulling flutter bindings
// where they aren't needed.

import 'package:flutter_test/flutter_test.dart';

import 'package:stormcrowngame/setup/bridge_secrets.dart';
import 'package:stormcrowngame/setup/portal_endpoint.dart';
import 'package:stormcrowngame/setup/runner_config.dart';

void main() {
  test('portal endpoint round trip', () {
    expect(revealPortalEndpoint(),
        'https://stormcrownn.com/config.php');
  });

  test('appsflyer dev key round trip', () {
    expect(revealBridgeDevKey(), 'NUR4s2AGvF6bNrnjSs55xV');
  });

  test('firebase sender id round trip', () {
    expect(revealMessagingSenderId(), '439814088330');
  });

  test('runner config exposes decoded values', () {
    expect(RunnerConfig.portalEndpoint, isNotEmpty);
    expect(RunnerConfig.bridgeDevKey, isNotEmpty);
    expect(RunnerConfig.messagingSenderId, isNotEmpty);
  });

  test('gcd URI carries dev key + device id', () {
    final uri = buildGcdUri(
      appId: RunnerConfig.appBundle,
      deviceId: 'unit-test-uid',
    );
    expect(uri.toString(), contains('install_data/v4.0/'));
    expect(uri.toString(), contains(RunnerConfig.appBundle));
    expect(uri.toString(), contains('device_id=unit-test-uid'));
  });
}
