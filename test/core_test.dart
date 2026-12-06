import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:appvault/core/crypto.dart';
import 'package:appvault/features/passwords/credential_editor.dart';
import 'package:appvault/ui/common.dart';

void main() {
  test('AES-GCM round trip and tamper detection', () async {
    final key = SecretKey(VaultCrypto.randomBytes(32));
    final sealed = await VaultCrypto.sealText(key, 'hunter2');
    expect(await VaultCrypto.openText(key, sealed), 'hunter2');
    final other = SecretKey(VaultCrypto.randomBytes(32));
    expect(() => VaultCrypto.openText(other, sealed), throwsA(anything));
  });

  test('wrapped data key only opens with the right password', () async {
    final salt = VaultCrypto.randomBytes(16);
    final dek = VaultCrypto.randomBytes(32);
    final kek = await VaultCrypto.deriveKek('correct horse battery', salt);
    final wrapped = await VaultCrypto.seal(kek, dek);
    final bad = await VaultCrypto.deriveKek('wrong password', salt);
    expect(() => VaultCrypto.open(bad, wrapped), throwsA(anything));
    expect(await VaultCrypto.open(kek, wrapped), dek);
  });

  test('generator respects length and sets', () {
    final p = generatePassword(length: 24, symbols: false);
    expect(p.length, 24);
    expect(RegExp(r'^[A-Za-z0-9]+$').hasMatch(p), isTrue);
  });

  test('strength estimate orders weak < strong', () {
    expect(strengthOf('abc').score < strengthOf('Tr0ub4dor&3-xylophone-91').score, isTrue);
  });
}
