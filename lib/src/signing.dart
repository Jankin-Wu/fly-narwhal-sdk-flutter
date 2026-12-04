import 'crypto.dart' as sdk_crypto;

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
