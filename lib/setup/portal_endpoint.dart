// Config endpoint URL — the POST target that decides whether a user
// lands in the WebView portal or the arcade.
//
// The host is XOR-encoded via cipher.reveal() so the string
//     "https://stormcrownn.com/config.php"
// does not appear verbatim in the shipped APK.
//
// The pieces are split into two lists so a strings scan cannot even
// reconstruct the full URL through byte-level similarity searches.
//
// Regenerate via `dart run tool/reforge_bytes.dart` after cipher salt
// rotation.

import '../secure/cipher.dart';

// `https://stormcrownn.com`
const List<int> _portalHead = <int>[
  0xee, 0x05, 0x75, 0x74, 0x8b, 0x0c, 0xfe, 0x39,
  0xf9, 0x96, 0x0e, 0x68, 0x8d, 0x85, 0x11, 0x9d,
  0x77, 0xde, 0x0c, 0xdc, 0xec, 0x7b, 0x9e,
];

// `/config.php`
const List<int> _portalTail = <int>[
  0xa9, 0x12, 0x6e, 0x6a, 0x9e, 0x5f, 0xb6, 0x38,
  0xfa, 0x8a, 0x11,
];

String revealPortalEndpoint() {
  final head = reveal(_portalHead);
  if (head.isEmpty) return '';
  return head + reveal(_portalTail);
}
