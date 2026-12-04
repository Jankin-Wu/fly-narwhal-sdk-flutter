import 'dart:convert';
import 'dart:math';

import 'constants.dart' show defaultApiKey, defaultApiSecret;
import 'crypto.dart' as sdk_crypto;

final Random _random = Random.secure();

/// The canonical `dataJsonMd5` value the server recomputes:
/// - JSON body when one is present (the exact bytes that are sent);
/// - otherwise the sorted, null-filtered query string;
/// - otherwise the MD5 of an empty string.
String buildDataJsonMd5({Map<String, dynamic>? query, String? bodyText}) {
  if (bodyText != null) return sdk_crypto.md5Hex(bodyText);
  if (query != null && query.isNotEmpty) {
    final keys = query.keys.where((key) => query[key] != null).toList()..sort();
    final source = keys.map((key) => '$key=${query[key]}').join('&');
    return sdk_crypto.md5Hex(source);
  }
  return sdk_crypto.md5Hex('');
}

class FnauthSignature {
  const FnauthSignature({
    required this.header,
    required this.ts,
    required this.nonce,
    required this.dataJsonMd5,
    required this.sig,
  });

  final String header;
  final String ts;
  final String nonce;
  final String dataJsonMd5;
  final String sig;
}

/// Builds the Fnauth header for an FNK2 code.
///
/// `sig = HMAC-SHA256(signKey, "FNK2_<METHOD>_<url>_<ts>_<nonce>_<md5>_<instanceId>")`.
FnauthSignature generateFnauth({
  required String method,
  required String url,
  required String keyIdHex,
  required List<int> signKey,
  required String instanceId,
  Map<String, dynamic>? query,
  String? bodyText,
  String? ts,
  String? nonce,
}) {
  final resolvedNonce = nonce ?? sdk_crypto.randomHex(16);
  final resolvedTs = ts ?? DateTime.now().millisecondsSinceEpoch.toString();
  final dataJsonMd5 = buildDataJsonMd5(query: query, bodyText: bodyText);
  final message = [
    'FNK2',
    method.toUpperCase(),
    url,
    resolvedTs,
    resolvedNonce,
    dataJsonMd5,
    instanceId,
  ].join('_');
  final sig = sdk_crypto.hmacSha256Hex(signKey, message);
  return FnauthSignature(
    header: 'keyid=$keyIdHex&ts=$resolvedTs&nonce=$resolvedNonce&sig=$sig',
    ts: resolvedTs,
    nonce: resolvedNonce,
    dataJsonMd5: dataJsonMd5,
    sig: sig,
  );
}

/// Canonical FNWB2 message bound to one Fnauth signature.
String buildFnwbMessage({
  required String method,
  required String url,
  required String ts,
  required String nonce,
  required String dataJsonMd5,
  required String instanceId,
  required String fnauthSig,
}) {
  return [
    'FNWB2',
    method.toUpperCase(),
    url,
    ts,
    nonce,
    dataJsonMd5,
    instanceId,
    fnauthSig,
  ].join('_');
}

class AuthxSignature {
  const AuthxSignature({
    required this.header,
    required this.nonce,
    required this.timestamp,
    required this.dataJsonMd5,
    required this.sign,
  });

  final String header;
  final String nonce;
  final String timestamp;
  final String dataJsonMd5;
  final String sign;
}

/// Builds the fnOS media Authx header.
///
/// `sign = MD5("<apiKey>_<path>_<nonce>_<timestamp>_<dataJsonMd5>_<apiSecret>")`.
AuthxSignature generateAuthx(
  String path, {
  Map<String, dynamic>? query,
  String? bodyText,
  String apiKey = defaultApiKey,
  String apiSecret = defaultApiSecret,
  String? nonce,
  String? timestamp,
}) {
  final resolvedNonce = nonce ?? _randomDigits();
  final resolvedTs =
      timestamp ?? DateTime.now().millisecondsSinceEpoch.toString();
  final dataJsonMd5 = buildDataJsonMd5(query: query, bodyText: bodyText);
  final sign = sdk_crypto.md5Hex([
    apiKey,
    path,
    resolvedNonce,
    resolvedTs,
    dataJsonMd5,
    apiSecret,
  ].join('_'));
  return AuthxSignature(
    header: 'nonce=$resolvedNonce&timestamp=$resolvedTs&sign=$sign',
    nonce: resolvedNonce,
    timestamp: resolvedTs,
    dataJsonMd5: dataJsonMd5,
    sign: sign,
  );
}

/// Signx binds the media Authx to the configured authorization code.
String generateSignx({
  required String path,
  required AuthxSignature authx,
  required String authCode,
  Map<String, dynamic>? query,
  String? bodyText,
}) {
  final dataJsonMd5 = buildDataJsonMd5(query: query, bodyText: bodyText);
  return sdk_crypto.sha256Hex(utf8.encode([
    authx.timestamp,
    authx.nonce,
    authx.sign,
    dataJsonMd5,
    path,
    authCode,
  ].join('_')));
}

String _randomDigits() => (100000 + _random.nextInt(900000)).toString();
