import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

Map<String, dynamic> loadVectors() {
  for (final candidate in <String>[
    '../conformance/vectors.json',
    'conformance/vectors.json',
    '../../conformance/vectors.json',
  ]) {
    final file = File(candidate);
    if (file.existsSync()) {
      return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    }
  }
  throw StateError('conformance/vectors.json not found');
}

void main() {
  final vectors = loadVectors();

  test('dataJsonMd5 matches the cross-language golden vectors', () {
    expect(buildDataJsonMd5(), vectors['dataJsonMd5']['empty']);
    expect(
      buildDataJsonMd5(
        query: Map<String, dynamic>.from(
          vectors['dataJsonMd5']['sortedQuery']['input'] as Map,
        ),
      ),
      vectors['dataJsonMd5']['sortedQuery']['md5'],
    );
  });

  test('FNK2 key id and derived signing key match', () async {
    final fnk2 = vectors['fnk2'] as Map<String, dynamic>;
    final code = Fnk2Code.tryParse(fnk2['code'] as String)!;
    expect(code.keyIdHex, fnk2['keyIdHex']);
    final signKey = await code.deriveSignKey();
    expect(
      signKey.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
      fnk2['signKeyHex'],
    );
  });

  test('Fnauth signature matches the golden vector', () async {
    final fnk2 = vectors['fnk2'] as Map<String, dynamic>;
    final fnauth = vectors['fnauth'] as Map<String, dynamic>;
    final code = Fnk2Code.tryParse(fnk2['code'] as String)!;
    final signKey = await code.deriveSignKey();
    final signature = generateFnauth(
      method: fnauth['method'] as String,
      url: fnauth['url'] as String,
      keyIdHex: code.keyIdHex,
      signKey: signKey,
      instanceId: fnauth['instanceId'] as String,
      ts: fnauth['ts'] as String,
      nonce: fnauth['nonce'] as String,
    );
    expect(signature.sig, fnauth['expectedHex']);
    expect(signature.header, contains('keyid=${fnk2['keyIdHex']}'));
  });

  test('FNWB2 canonical message matches the golden vector', () {
    expect(
      buildFnwbMessage(
        method: 'GET',
        url: '/api/danmu/get',
        ts: '1731000000000',
        nonce: '00112233445566778899aabbccddeeff',
        dataJsonMd5: 'bea65d55300ad20387d9fcf8b69d050a',
        instanceId: 'macos-arm64-fn-0123456789abcdef',
        fnauthSig:
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      ),
      vectors['fnwbMessage'],
    );
  });

  test('Authx and Signx match the golden vectors', () {
    final authx = vectors['authx'] as Map<String, dynamic>;
    final query = Map<String, dynamic>.from(authx['query'] as Map);
    final generated = generateAuthx(
      authx['path'] as String,
      query: query,
      nonce: authx['nonce'] as String,
      timestamp: authx['timestamp'] as String,
    );
    expect(generated.header, authx['header']);
    expect(generated.dataJsonMd5, authx['dataJsonMd5']);
    expect(
      generateSignx(
        path: authx['path'] as String,
        authx: generated,
        authCode: (vectors['fnk2'] as Map<String, dynamic>)['code'] as String,
        query: query,
      ),
      authx['signx'],
    );
  });

  test('v2 response envelope decrypts to the golden plaintext', () async {
    final response = vectors['responseDecrypt'] as Map<String, dynamic>;
    final fnk2 = vectors['fnk2'] as Map<String, dynamic>;
    final code = Fnk2Code.tryParse(fnk2['code'] as String)!;
    final signKey = await code.deriveSignKey();
    final keyx = decodeBase64UrlNoPadding(response['keyxBase64Url'] as String);
    final plaintext = await decryptResponseEnvelope(
      payloadBase64Url: response['payloadBase64Url'] as String,
      signKey: signKey,
      keyx: keyx,
    );
    expect(plaintext, response['plaintext']);
  });
}
