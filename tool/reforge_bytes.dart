// Utility: regenerate the XOR-obfuscated byte lists used in setup/ files.
//
// Usage:
//   dart run tool/reforge_bytes.dart
//
// Do NOT use PowerShell foreach loops to encode — 32-bit overflow gives
// wrong bytes and the resulting UA/URL will look like garbage at runtime.

// ignore_for_file: avoid_relative_lib_imports, avoid_print

import '../lib/secure/cipher.dart';

void _dump(String label, String plain) {
  final encoded = conceal(plain);
  final hex = encoded.map((b) => '0x${b.toRadixString(16).padLeft(2, '0')}').toList();
  final buffer = StringBuffer();
  buffer.writeln('// $label = "$plain"');
  buffer.writeln('const List<int> _${label}Bytes = <int>[');
  for (var i = 0; i < hex.length; i += 8) {
    final line = hex.sublist(i, i + 8 > hex.length ? hex.length : i + 8).join(', ');
    buffer.writeln('  $line,');
  }
  buffer.writeln('];');
  print(buffer);

  // Sanity: round-trip.
  final round = reveal(encoded);
  if (round != plain) {
    print('  !! ROUND TRIP MISMATCH for $label: got "$round"');
  }
}

void main() {
  _dump('portalHead', 'https://stormcrownn.com');
  _dump('portalTail', '/config.php');

  _dump('bridgeDevKey', 'NUR4s2AGvF6bNrnjSs55xV');
  _dump('messagingSender', '439814088330');

  _dump('gcdHost', 'https://gcdsdk.appsflyer.com/install_data/v4.0/');

  _dump('chromeTag', '149.0.7827.163');
  _dump('webkitTag', '537.36');
}
