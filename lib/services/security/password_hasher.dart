import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

class HashedPassword {
  const HashedPassword({required this.hashBase64, required this.saltBase64});

  final String hashBase64;
  final String saltBase64;
}

class PasswordHasher {
  PasswordHasher._();

  static const int iterations = 100000;
  static const int keyLength = 32;

  static Uint8List randomBytes(int length) {
    final rng = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => rng.nextInt(256)),
    );
  }

  static HashedPassword hash(String password, {int? iterationOverride}) {
    final salt = randomBytes(16);
    final derived = _derive(
      password,
      salt,
      iterationOverride ?? iterations,
    );
    return HashedPassword(
      hashBase64: base64Encode(derived),
      saltBase64: base64Encode(salt),
    );
  }

  static bool verify(
    String password, {
    required String hashBase64,
    required String saltBase64,
    int? iterationOverride,
  }) {
    if (hashBase64.isEmpty || saltBase64.isEmpty) return false;
    try {
      final salt = base64Decode(saltBase64);
      final expected = base64Decode(hashBase64);
      final actual = _derive(
        password,
        Uint8List.fromList(salt),
        iterationOverride ?? iterations,
      );
      if (actual.length != expected.length) return false;
      var diff = 0;
      for (var i = 0; i < actual.length; i++) {
        diff |= actual[i] ^ expected[i];
      }
      return diff == 0;
    } catch (_) {
      return false;
    }
  }

  static Uint8List _derive(String password, Uint8List salt, int iters) {
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64));
    derivator.init(Pbkdf2Parameters(salt, iters, keyLength));
    return derivator.process(Uint8List.fromList(utf8.encode(password)));
  }
}
