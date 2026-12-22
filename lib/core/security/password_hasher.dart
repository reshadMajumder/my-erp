import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Pure-Dart PBKDF2-HMAC-SHA256 password hasher with per-user random salt
/// and constant-time comparison.
class PasswordHasher {
  const PasswordHasher._();

  static const int defaultIterations = 100000;
  static const int _saltLength = 16;
  static const int _keyLength = 32;
  static const String _scheme = 'pbkdf2_sha256';

  static String hashPassword(
    String password, {
    int iterations = defaultIterations,
    Uint8List? salt,
  }) {
    final usedSalt = salt ?? _generateSalt(_saltLength);
    final derived = _pbkdf2(
      passwordBytes: utf8.encode(password),
      salt: usedSalt,
      iterations: iterations,
      keyLength: _keyLength,
    );
    final saltB64 = base64Encode(usedSalt);
    final hashB64 = base64Encode(derived);
    return '$_scheme\$$iterations\$$saltB64\$$hashB64';
  }

  static bool verifyPassword(String password, String storedHash) {
    try {
      final parts = storedHash.split(r'$');
      if (parts.length != 4 || parts[0] != _scheme) return false;
      final iterations = int.tryParse(parts[1]);
      if (iterations == null || iterations < 1000) return false;
      final salt = base64Decode(parts[2]);
      final expected = base64Decode(parts[3]);
      final actual = _pbkdf2(
        passwordBytes: utf8.encode(password),
        salt: salt,
        iterations: iterations,
        keyLength: expected.length,
      );
      return _constantTimeEquals(actual, expected);
    } catch (_) {
      return false;
    }
  }

  static String? validateEmail(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Email is required.';
    final regex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!regex.hasMatch(trimmed)) return 'Enter a valid email address.';
    return null;
  }

  static String? validateNewPassword(String raw) {
    if (raw.length < 8) return 'Password must be at least 8 characters.';
    return null;
  }

  static Uint8List _generateSalt(int length) {
    final rng = Random.secure();
    return Uint8List.fromList(List<int>.generate(length, (_) => rng.nextInt(256)));
  }

  static Uint8List _pbkdf2({
    required List<int> passwordBytes,
    required List<int> salt,
    required int iterations,
    required int keyLength,
  }) {
    final hmac = Hmac(sha256, passwordBytes);
    const hashLen = 32; // SHA-256 digest length
    final blockCount = (keyLength / hashLen).ceil();
    final out = BytesBuilder(copy: false);

    for (var blockIndex = 1; blockIndex <= blockCount; blockIndex++) {
      final blockSalt = Uint8List(salt.length + 4);
      blockSalt.setRange(0, salt.length, salt);
      blockSalt[salt.length] = (blockIndex >> 24) & 0xff;
      blockSalt[salt.length + 1] = (blockIndex >> 16) & 0xff;
      blockSalt[salt.length + 2] = (blockIndex >> 8) & 0xff;
      blockSalt[salt.length + 3] = blockIndex & 0xff;

      var u = Uint8List.fromList(hmac.convert(blockSalt).bytes);
      final t = Uint8List.fromList(u);

      for (var i = 1; i < iterations; i++) {
        u = Uint8List.fromList(hmac.convert(u).bytes);
        for (var j = 0; j < hashLen; j++) {
          t[j] ^= u[j];
        }
      }
      out.add(t);
    }

    final full = out.takeBytes();
    return Uint8List.fromList(full.sublist(0, keyLength));
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
