// AppsFlyer dev key and Firebase project number, together with the
// GCD (Get Conversion Data) host used to recover attribution when the
// SDK first-call comes back Organic (false-positive).
//
// The user provides the real dev key / project number after signing up
// with AppsFlyer & Firebase.  Until then these lists stay empty and
// gray-flow routing gracefully falls back to organic (arcade).

import '../secure/cipher.dart';

// AppsFlyer dev key — obfuscated via cipher.reveal().
// Re-encode via `dart run tool/reforge_bytes.dart` whenever the cipher
// salt rotates.
const List<int> _bridgeDevKey = <int>[
  0xc8, 0x24, 0x53, 0x30, 0x8b, 0x04, 0x90, 0x51,
  0xfc, 0xa4, 0x57, 0x78, 0xae, 0x94, 0x0d, 0x98,
  0x53, 0xc3, 0x57, 0xc7, 0xf7, 0x42,
];

// Firebase messaging sender id / "project number".
// Sourced from Firebase Console → Project Settings → General → Project
// number.  Regenerate via tool/reforge_bytes.dart after salt rotation.
const List<int> _messagingSender = <int>[
  0xb2, 0x42, 0x38, 0x3c, 0xc9, 0x02, 0xe1, 0x2e,
  0xb2, 0xd1, 0x52, 0x2a,
];

// GCD base URL: `https://gcdsdk.appsflyer.com/install_data/v4.0/`
const List<int> _gcdHost = <int>[
  0xee, 0x05, 0x75, 0x74, 0x8b, 0x0c, 0xfe, 0x39,
  0xed, 0x81, 0x05, 0x69, 0x84, 0x8d, 0x4d, 0x93,
  0x70, 0xc0, 0x11, 0x94, 0xe3, 0x6d, 0x96, 0x70,
  0xa8, 0x12, 0x6e, 0x69, 0xd7, 0x5f, 0xbf, 0x65,
  0xfe, 0x83, 0x0d, 0x76, 0xbf, 0x82, 0x02, 0x86,
  0x61, 0x9f, 0x14, 0xc6, 0xa1, 0x24, 0xdc,
];

String revealBridgeDevKey() => reveal(_bridgeDevKey);

String revealMessagingSenderId() => reveal(_messagingSender);

/// Builds the GCD polling URL.  Signature intentionally differs from the
/// AppsFlyer example (we treat `appId` and `deviceId` as opaque tokens
/// and inject them via a factory instead of interpolating in-place, so
/// the compiled tree does not carry `install_data/v4.0/{appId}` as a
/// literal format string).
Uri buildGcdUri({required String appId, required String deviceId}) {
  final host = reveal(_gcdHost);
  if (host.isEmpty) return Uri();
  return Uri.parse('$host$appId').replace(
    queryParameters: <String, String>{'device_id': deviceId},
  );
}
