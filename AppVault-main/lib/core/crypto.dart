import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';

/// Thin wrapper over vetted primitives (no custom crypto):
///  - Argon2id derives a key-encryption key (KEK) from the master password
///  - AES-256-GCM seals everything (random 12-byte nonce, 16-byte MAC)
class VaultCrypto {
  static final _aes = AesGcm.with256bits();
  static final _kdf = Argon2id(memory: 19456, parallelism: 1, iterations: 2, hashLength: 32);

  static List<int> randomBytes(int n) {
    final r = Random.secure();
    return List<int>.generate(n, (_) => r.nextInt(256));
  }

  static Future<SecretKey> deriveKek(String password, List<int> salt) =>
      _kdf.deriveKeyFromPassword(password: password, nonce: salt);

  static Future<String> seal(SecretKey key, List<int> plain) async {
    final box = await _aes.encrypt(plain, secretKey: key);
    return base64Encode(box.concatenation());
  }

  static Future<List<int>> open(SecretKey key, String b64) async {
    final box = SecretBox.fromConcatenation(base64Decode(b64), nonceLength: 12, macLength: 16);
    return _aes.decrypt(box, secretKey: key); // throws if tampered / wrong key
  }

  static Future<String> sealText(SecretKey k, String s) => seal(k, utf8.encode(s));
  static Future<String> openText(SecretKey k, String b64) async => utf8.decode(await open(k, b64));
}
