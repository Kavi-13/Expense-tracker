import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// App-lock PIN rules and hashing. The PIN itself is never stored: only
/// PBKDF2-HMAC-SHA256(pin, random salt, [iterations]).
class PinHash {
  PinHash._();

  static const minLength = 4, maxLength = 6;

  /// Default work factor: slow enough to make guessing from a copied hash costly,
  /// fast enough (well under a second on a phone) to unlock.
  static const defaultIterations = 60000;

  static bool isValid(String pin) =>
      pin.length >= minLength && pin.length <= maxLength && RegExp(r'^\d+$').hasMatch(pin);

  static Uint8List newSalt([Random? random]) {
    final r = random ?? Random.secure();
    return Uint8List.fromList(List.generate(16, (_) => r.nextInt(256)));
  }

  /// PBKDF2 (RFC 8018) with HMAC-SHA256, one 32-byte block.
  static Uint8List derive(String pin, List<int> salt, int iterations) {
    final hmac = Hmac(sha256, utf8.encode(pin));
    var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final out = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out;
  }

  /// Compares in constant time (for equal lengths).
  static bool same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
