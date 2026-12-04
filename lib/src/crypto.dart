import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';

/// HKDF salt shared by the signing key and the response envelope.
const String hkdfSalt = 'flynarwhal';
const String signKeyInfo = 'flynarwhal_sign_v2';
const String responseKeyInfoPrefix = 'flynarwhal_resp_v2';

final Hkdf _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
final AesGcm _aesGcm = AesGcm.with256bits();
final Random _secureRandom = Random.secure();

Uint8List randomBytes(int length) {
  return Uint8List.fromList(
    List<int>.generate(length, (_) => _secureRandom.nextInt(256)),
  );
}

String randomHex(int byteLength) {
  return randomBytes(byteLength)
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
}

String md5Hex(String value) {
  return crypto.md5.convert(utf8.encode(value)).toString();
}

String sha256Hex(List<int> value) {
  return crypto.sha256.convert(value).toString();
}

Future<List<int>> deriveSignKey(List<int> codeSecret) async {
  final key = await _hkdf.deriveKey(
    secretKey: SecretKey(codeSecret),
    nonce: utf8.encode(hkdfSalt),
    info: utf8.encode(signKeyInfo),
  );
  return key.extractBytes();
}

String hmacSha256Hex(List<int> key, String message) {
  return crypto.Hmac(crypto.sha256, key)
      .convert(utf8.encode(message))
      .toString();
}

Future<List<int>> deriveResponseKey({
  required List<int> signKey,
  required List<int> keyx,
}) async {
  final key = await _hkdf.deriveKey(
    secretKey: SecretKey(signKey),
    nonce: utf8.encode(hkdfSalt),
    info: <int>[...utf8.encode(responseKeyInfoPrefix), ...keyx],
  );
  return key.extractBytes();
}

String encodeBase64UrlNoPadding(List<int> bytes) {
  return base64Url.encode(bytes).replaceAll('=', '');
}

Uint8List decodeBase64UrlNoPadding(String value) {
  final padding = (4 - value.length % 4) % 4;
  return base64Url.decode(value.padRight(value.length + padding, '='));
}

/// Decrypts the v2 response envelope:
/// `[0x02][12-byte nonce][ciphertext][16-byte tag]`.
Future<String> decryptResponseEnvelope({
  required String payloadBase64Url,
  required List<int> signKey,
  required List<int> keyx,
}) async {
  final payload = decodeBase64UrlNoPadding(payloadBase64Url);
  if (payload.length < 1 + 12 + 16) {
    throw const FormatException('Invalid FlyNarwhal encrypted payload');
  }
  if (payload.first != 2) {
    throw const FormatException(
      'Only FNK2 (v2) encrypted responses are supported',
    );
  }
  final nonce = payload.sublist(1, 13);
  final sealed = payload.sublist(13);
  final cipherText = sealed.sublist(0, sealed.length - 16);
  final mac = sealed.sublist(sealed.length - 16);
  final responseKey = await deriveResponseKey(signKey: signKey, keyx: keyx);
  final clear = await _aesGcm.decrypt(
    SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
    secretKey: SecretKey(responseKey),
  );
  return utf8.decode(clear);
}
