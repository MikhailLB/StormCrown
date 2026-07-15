// Small, dependency-free XOR string obfuscator.
//
// Sensitive constants (config host, AppsFlyer dev key, Firebase project #,
// browser version tokens) live in this project as pre-encoded byte lists.
// The plaintext is never present in the compiled binary — a grep on the
// APK does not surface the affiliate domain or SDK credentials.
//
// The mixing key is derived from a per-project ASCII phrase.  Two apps
// built from the same template MUST use different phrases so the produced
// byte lists do not collide.
//
// To rotate secrets for this project:
//   1. Change [_saltPhrase] below (any non-empty ASCII, 6-14 chars).
//   2. Re-run `dart run tool/reforge_bytes.dart` (see comments there)
//      and paste the freshly encoded lists into bridge_secrets.dart,
//      portal_endpoint.dart and device_agent.dart.

import 'dart:typed_data';

/// Unique to Storm Crown.  Changing this invalidates every existing
/// encoded byte list — never edit without regenerating the payloads.
const String _saltPhrase = 'ThunderCrown7';

// 24-byte scramble stream derived from the salt phrase.  We deliberately
// avoid `dart:math` and third-party PRNGs so this compiles unchanged on
// every Dart runtime.  The generator combines a Fowler–Noll–Vo hash of
// the phrase with a simple xorshift walk — it is not cryptographic, and
// it does not need to be.  All we want is deterministic per-project
// randomness that survives obfuscated release builds.
final Uint8List _stream = _forgeStream(_saltPhrase);

Uint8List _forgeStream(String salt) {
  const streamLen = 24;
  const fnvPrime = 0x01000193;
  var hash = 0x811C9DC5;
  for (final code in salt.codeUnits) {
    hash = (hash ^ code) & 0xFFFFFFFF;
    hash = (hash * fnvPrime) & 0xFFFFFFFF;
  }
  final out = Uint8List(streamLen);
  var state = hash == 0 ? 0xDEADBEEF : hash;
  for (var i = 0; i < streamLen; i++) {
    // xorshift32
    state ^= (state << 13) & 0xFFFFFFFF;
    state ^= state >> 17;
    state ^= (state << 5) & 0xFFFFFFFF;
    state &= 0xFFFFFFFF;
    out[i] = (state ^ (state >> 8) ^ (state >> 16) ^ (state >> 24)) & 0xFF;
  }
  return out;
}

/// Decodes an XOR-obfuscated byte list into its plaintext string form.
/// Used pervasively by the setup/ module.
String reveal(List<int> encoded) {
  if (encoded.isEmpty) return '';
  final out = Uint8List(encoded.length);
  final k = _stream;
  for (var i = 0; i < encoded.length; i++) {
    out[i] = encoded[i] ^ k[i % k.length];
  }
  return String.fromCharCodes(out);
}

/// Encoder counterpart — used from a local dev script (see the header
/// comment on this file) to regenerate the payloads.  It is safe to leave
/// in the release binary because it only accepts plaintext already
/// present in the caller's source.
List<int> conceal(String plain) {
  final bytes = plain.codeUnits;
  final out = List<int>.filled(bytes.length, 0);
  final k = _stream;
  for (var i = 0; i < bytes.length; i++) {
    out[i] = bytes[i] ^ k[i % k.length];
  }
  return out;
}
