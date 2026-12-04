import 'dart:convert';
import 'dart:typed_data';

import 'constants.dart';
import 'crypto.dart' as sdk_crypto;

/// Parsed per-client authorization code.
///
/// Format: `FNK2_<base64url(32 random bytes)>`. The plaintext never travels;
/// requests prove possession through Fnauth.
class Fnk2Code {
  Fnk2Code._(this.fullCode, this.secret);

  final String fullCode;
  final Uint8List secret;

  static bool isFnk2(String? code) =>
      code != null && code.startsWith(fnk2Prefix);

  static Fnk2Code? tryParse(String? code) {
    if (!isFnk2(code)) return null;
    try {
      final secret = sdk_crypto.decodeBase64UrlNoPadding(
        code!.substring(fnk2Prefix.length),
      );
      if (secret.length != 32) return null;
      return Fnk2Code._(code, secret);
    } on FormatException {
      return null;
    }
  }

  /// `keyid` in the Fnauth header: SHA-256 of the full code string.
  String get keyIdHex => sdk_crypto.sha256Hex(utf8.encode(fullCode));

  Future<List<int>> deriveSignKey() => sdk_crypto.deriveSignKey(secret);
}
