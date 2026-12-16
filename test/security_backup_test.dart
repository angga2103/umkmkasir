import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:umkm_kasir/domain/models/user_account.dart';
import 'package:umkm_kasir/services/security/backup_crypto_service.dart';
import 'package:umkm_kasir/services/security/password_hasher.dart';

void main() {
  group('PasswordHasher & RBAC', () {
    test('hashes with unique salt and verifies PBKDF2-HMAC-SHA256', () {
      final h1 = PasswordHasher.hash('RahasiaToko123', iterationOverride: 1000);
      final h2 = PasswordHasher.hash('RahasiaToko123', iterationOverride: 1000);
      expect(h1.saltBase64, isNot(h2.saltBase64));
      expect(h1.hashBase64, isNot(h2.hashBase64));

      expect(
        PasswordHasher.verify(
          'RahasiaToko123',
          hashBase64: h1.hashBase64,
          saltBase64: h1.saltBase64,
          iterationOverride: 1000,
        ),
        isTrue,
      );
      expect(
        PasswordHasher.verify(
          'SalahPass',
          hashBase64: h1.hashBase64,
          saltBase64: h1.saltBase64,
          iterationOverride: 1000,
        ),
        isFalse,
      );
    });

    test('RBAC restricts backup and restore to Admin only', () {
      expect(UserRole.admin.canBackupRestore, isTrue);
      expect(UserRole.admin.canManageSecurity, isTrue);
      expect(UserRole.employee.canBackupRestore, isFalse);
      expect(UserRole.employee.canManageSecurity, isFalse);
    });
  });

  group('BackupCryptoService AES-256-GCM', () {
    const samplePayload =
        '{"version":"4.0-kbackup","data":{"products":[{"name":"Beras 5kg","sellPrice":65000}]}}';

    test('encrypts payload unreadable as plaintext and decrypts with valid passphrase', () async {
      final encrypted = await BackupCryptoService.encryptBackup(
        plainJson: samplePayload,
        passphrase: 'StrongBackupPassword!2026',
        appVersion: '1.1.0',
        dbVersion: 2,
        createdBy: 'admin',
        iterations: 10000,
      );

      // Verify binary magic header and ensure JSON content is NOT readable in raw bytes
      expect(ascii.decode(encrypted.sublist(0, 8)), 'KUMKMBAK');
      final asLatin = latin1.decode(encrypted);
      expect(asLatin.contains('Beras 5kg'), isFalse);
      expect(asLatin.contains('65000'), isFalse);

      final decrypted = await BackupCryptoService.decryptBackup(
        fileBytes: encrypted,
        passphrase: 'StrongBackupPassword!2026',
        maxSupportedDbVersion: 2,
      );
      expect(decrypted.payloadJson, samplePayload);
      expect(decrypted.header.algorithm, 'AES-256-GCM');
      expect(decrypted.header.dbVersion, 2);
    });

    test('rejects wrong passphrase, tampered ciphertext, corrupted file, and incompatible dbVersion', () async {
      final encrypted = await BackupCryptoService.encryptBackup(
        plainJson: samplePayload,
        passphrase: 'StrongBackupPassword!2026',
        appVersion: '1.1.0',
        dbVersion: 2,
        createdBy: 'admin',
        iterations: 10000,
      );

      // Wrong password
      await expectLater(
        BackupCryptoService.decryptBackup(
          fileBytes: encrypted,
          passphrase: 'WrongPassword123',
          maxSupportedDbVersion: 2,
        ),
        throwsA(isA<BackupCryptoException>()),
      );

      // Tamper 1 bit in encrypted payload / tag
      final tampered = Uint8List.fromList(encrypted);
      tampered[tampered.length - 5] ^= 0x01;
      await expectLater(
        BackupCryptoService.decryptBackup(
          fileBytes: tampered,
          passphrase: 'StrongBackupPassword!2026',
          maxSupportedDbVersion: 2,
        ),
        throwsA(isA<BackupCryptoException>()),
      );

      // Incompatible future DB version
      await expectLater(
        BackupCryptoService.decryptBackup(
          fileBytes: encrypted,
          passphrase: 'StrongBackupPassword!2026',
          maxSupportedDbVersion: 1,
        ),
        throwsA(isA<BackupCryptoException>()),
      );

      // Plain JSON rejected as .kbackup
      await expectLater(
        BackupCryptoService.decryptBackup(
          fileBytes: Uint8List.fromList(utf8.encode(samplePayload)),
          passphrase: 'StrongBackupPassword!2026',
          maxSupportedDbVersion: 2,
        ),
        throwsA(isA<BackupCryptoException>()),
      );
    });
  });
}
