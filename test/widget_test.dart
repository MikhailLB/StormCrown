// Smoke test kept intentionally minimal.  The real gray-flow paths
// depend on plugin channels (AppsFlyer, Firebase Messaging, secure
// storage) that are unavailable in the widget-test harness — we just
// verify the module compiles.

import 'package:flutter_test/flutter_test.dart';

import 'package:stormcrowngame/secure/cipher.dart';

void main() {
  test('cipher round trip', () {
    for (final s in [
      '',
      'stormcrown',
      'https://stormcrownn.com/config.php',
      'appid/com.stormcrwn.stormcrowngame appname/StormCrown',
    ]) {
      expect(reveal(conceal(s)), s);
    }
  });
}
