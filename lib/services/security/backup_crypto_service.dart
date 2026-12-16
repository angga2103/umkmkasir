import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

class BackupHeader {
  const BackupHeader({
    required this.formatVersion,
    required this.algorithm,
    required this.kdf,
    required this.iterations,
    required this.saltBase64,
    required this.ivBase64,
    required this.appVersion,
    required this.dbVersion,
    required this.createdAt,
    required this.createdBy,
  });

  final int formatVersion;
  final String algorithm;
  final String kdf;
  final int iterations;
  final String saltBase64;
  final String ivBase64;
  final String appVersion;
  final int dbVersion;
  final String createdAt;
  final String createdBy;

  Map<String, dynamic> toJson() => {
        'v': formatVersion,
        'alg': algorithm,
        'kdf': kdf,
        'iter': iterations,
        'salt': saltBase64,
        'iv': ivBase64,
        'appVersion': appVersion,
        'dbVersion': dbVersion,
        'createdAt': createdAt,
        'createdBy': createdBy,
      };

  factory BackupHeader.fromJson(Map<String, dynamic> map) {
    return BackupHeader(
      formatVersion: (map['v'] as num?)?.toInt() ?? 0,
      algorithm: map['alg']?.toString() ?? '',
      kdf: map['kdf']?.toString() ?? '',
      iterations: (map['iter'] as num?)?.toInt() ?? 0,
      saltBase64: map['salt']?.toString() ?? '',
      ivBase64: map['iv']?.toString() ?? '',
      appVersion: map['appVersion']?.toString() ?? '',
      dbVersion: (map['dbVersion'] as num?)?.toInt() ?? 0,
      createdAt: map['createdAt']?.toString() ?? '',
      createdBy: map['createdBy']?.toString() ?? '',
    );
  }
}

class DecryptedBackupResult {
  const DecryptedBackupResult({
    required this.header,
    required this.payloadJson,
  });

  final BackupHeader header;
  final String payloadJson;
}

class BackupCryptoException implements Exception {
  const BackupCryptoException(this.message);
  final String message;

  @override
  String toString() => message;
}

class BackupCryptoService {
  BackupCryptoService._();

  static const String magicString = 'KUMKMBAK';
  static const int currentFormatVersion = 1;
  static const String algorithmId = 'AES-256-GCM';
  static const String kdfId = 'PBKDF2-HMAC-SHA256';
  static const int defaultIterations = 120000;
  static const int keyLengthBytes = 32; // 256-bit
  static const int saltLengthBytes = 16;
  static const int ivLengthBytes = 12; // 96-bit GCM nonce
  static const int gcmTagBits = 128; // 16-byte authentication tag

  static void validatePassphrase(String passphrase) {
    if (passphrase.trim().length < 8) {
      throw const BackupCryptoException(
        'Passphrase enkripsi minimal 8 karakter.',
      );
    }
  }

  /// Encrypts [plainJson] using AES-256-GCM with a key derived via PBKDF2-HMAC-SHA256
  /// inside a background isolate so the UI thread never stutters.
  static Future<Uint8List> encryptBackup({
    required String plainJson,
    required String passphrase,
    required String appVersion,
    required int dbVersion,
    required String createdBy,
    int iterations = defaultIterations,
  }) async {
    validatePassphrase(passphrase);
    final rng = Random.secure();
    final salt = Uint8List.fromList(
      List<int>.generate(saltLengthBytes, (_) => rng.nextInt(256)),
    );
    final iv = Uint8List.fromList(
      List<int>.generate(ivLengthBytes, (_) => rng.nextInt(256)),
    );
    final createdAt = DateTime.now().toUtc().toIso8601String();

    return Isolate.run(() {
      return encryptSync(
        plainJson: plainJson,
        passphrase: passphrase,
        salt: salt,
        iv: iv,
        appVersion: appVersion,
        dbVersion: dbVersion,
        createdAt: createdAt,
        createdBy: createdBy,
        iterations: iterations,
      );
    });
  }

  /// Validates format header + decrypts + verifies GCM authentication tag in an isolate.
  static Future<DecryptedBackupResult> decryptBackup({
    required Uint8List fileBytes,
    required String passphrase,
    required int maxSupportedDbVersion,
  }) async {
    if (passphrase.isEmpty) {
      throw const BackupCryptoException('Passphrase backup wajib diisi.');
    }
    return Isolate.run(() {
      return decryptSync(
        fileBytes: fileBytes,
        passphrase: passphrase,
        maxSupportedDbVersion: maxSupportedDbVersion,
      );
    });
  }

  /// Inspects only the unencrypted authenticated header (without decrypting payload)
  /// to validate file magic, format version, and database version compatibility.
  static BackupHeader inspectHeader(Uint8List fileBytes) {
    if (fileBytes.length < 14) {
      throw const BackupCryptoException('File backup rusak atau terlalu pendek.');
    }
    final magic = ascii.decode(fileBytes.sublist(0, 8), allowInvalid: true);
    if (magic != magicString) {
      throw const BackupCryptoException(
        'Format file bukan backup terenkripsi (.kbackup) yang valid.',
      );
    }

    final byteData = ByteData.sublistView(fileBytes);
    final formatVersion = byteData.getUint16(8, Endian.big);
    if (formatVersion != currentFormatVersion) {
      throw BackupCryptoException(
        'Versi format backup ($formatVersion) tidak didukung.',
      );
    }

    final headerLen = byteData.getUint32(10, Endian.big);
    if (headerLen <= 0 || 14 + headerLen >= fileBytes.length) {
      throw const BackupCryptoException('Header file backup rusak.');
    }

    try {
      final headerBytes = fileBytes.sublist(14, 14 + headerLen);
      final map = jsonDecode(utf8.decode(headerBytes)) as Map<String, dynamic>;
      final header = BackupHeader.fromJson(map);
      if (header.algorithm != algorithmId || header.kdf != kdfId) {
        throw const BackupCryptoException(
          'Algoritma enkripsi backup tidak didukung.',
        );
      }
      if (header.iterations < 10000) {
        throw const BackupCryptoException(
          'Parameter KDF pada file backup tidak aman/tidak valid.',
        );
      }
      return header;
    } catch (e) {
      if (e is BackupCryptoException) rethrow;
      throw const BackupCryptoException('Metadata header backup tidak valid.');
    }
  }

  static Uint8List encryptSync({
    required String plainJson,
    required String passphrase,
    required Uint8List salt,
    required Uint8List iv,
    required String appVersion,
    required int dbVersion,
    required String createdAt,
    required String createdBy,
    int iterations = defaultIterations,
  }) {
    final header = BackupHeader(
      formatVersion: currentFormatVersion,
      algorithm: algorithmId,
      kdf: kdfId,
      iterations: iterations,
      saltBase64: base64Encode(salt),
      ivBase64: base64Encode(iv),
      appVersion: appVersion,
      dbVersion: dbVersion,
      createdAt: createdAt,
      createdBy: createdBy,
    );

    final headerJsonBytes = utf8.encode(jsonEncode(header.toJson()));
    final prefix = BytesBuilder()
      ..add(ascii.encode(magicString))
      ..add(_uint16BE(currentFormatVersion))
      ..add(_uint32BE(headerJsonBytes.length))
      ..add(headerJsonBytes);
    final aad = prefix.toBytes();

    final compressedPayload = Uint8List.fromList(
      ZLibCodec(level: 6).encode(utf8.encode(plainJson)),
    );

    final key = _deriveKey(passphrase, salt, iterations);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(
        true,
        AEADParameters(
          KeyParameter(key),
          gcmTagBits,
          iv,
          aad,
        ),
      );
    final cipherTextWithTag = cipher.process(compressedPayload);

    return (BytesBuilder()
          ..add(aad)
          ..add(cipherTextWithTag))
        .toBytes();
  }

  static DecryptedBackupResult decryptSync({
    required Uint8List fileBytes,
    required String passphrase,
    required int maxSupportedDbVersion,
  }) {
    final header = inspectHeader(fileBytes);
    if (header.dbVersion <= 0 || header.dbVersion > maxSupportedDbVersion) {
      throw BackupCryptoException(
        'Versi database backup (v${header.dbVersion}) tidak kompatibel dengan aplikasi (v$maxSupportedDbVersion).',
      );
    }

    final byteData = ByteData.sublistView(fileBytes);
    final headerLen = byteData.getUint32(10, Endian.big);
    final payloadOffset = 14 + headerLen;
    final aad = fileBytes.sublist(0, payloadOffset);
    final cipherTextWithTag = fileBytes.sublist(payloadOffset);

    if (cipherTextWithTag.length <= 16) {
      throw const BackupCryptoException('Payload backup korup atau terpotong.');
    }

    final salt = Uint8List.fromList(base64Decode(header.saltBase64));
    final iv = Uint8List.fromList(base64Decode(header.ivBase64));
    if (salt.length != saltLengthBytes || iv.length != ivLengthBytes) {
      throw const BackupCryptoException('Salt atau IV backup tidak valid.');
    }

    final key = _deriveKey(passphrase, salt, header.iterations);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(
        false,
        AEADParameters(
          KeyParameter(key),
          gcmTagBits,
          iv,
          aad,
        ),
      );

    try {
      final compressedPlain = cipher.process(cipherTextWithTag);
      final plainBytes = ZLibCodec().decode(compressedPlain);
      final payloadJson = utf8.decode(plainBytes);
      return DecryptedBackupResult(header: header, payloadJson: payloadJson);
    } on InvalidCipherTextException {
      throw const BackupCryptoException(
        'Dekripsi gagal: passphrase salah atau file backup telah dimodifikasi/rusak.',
      );
    } catch (_) {
      throw const BackupCryptoException(
        'File backup rusak atau gagal didekompresi.',
      );
    }
  }

  static Uint8List _deriveKey(String passphrase, Uint8List salt, int iters) {
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64));
    derivator.init(Pbkdf2Parameters(salt, iters, keyLengthBytes));
    return derivator.process(Uint8List.fromList(utf8.encode(passphrase)));
  }

  static Uint8List _uint16BE(int v) {
    final b = ByteData(2)..setUint16(0, v, Endian.big);
    return b.buffer.asUint8List();
  }

  static Uint8List _uint32BE(int v) {
    final b = ByteData(4)..setUint32(0, v, Endian.big);
    return b.buffer.asUint8List();
  }
}
