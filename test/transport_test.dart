import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'vectors_test.dart' show loadVectors;

class FakeSigner implements WhiteboxSignerLike {
  FakeSigner(this.signature);

  final String signature;
  final List<String> messages = <String>[];

  @override
  String sign(String message) {
    messages.add(message);
    return signature;
  }
}

void main() {
  final vectors = loadVectors();
  final code = vectors['fnk2']['code'] as String;
  const instanceId = 'macos-arm64-fn-0123456789abcdef';

  http.Client recordingClient(List<http.Request> requests) {
    return MockClient((request) async {
      requests.add(request);
      return http.Response(
        jsonEncode({'code': 0, 'msg': 'ok', 'data': '9.9.9'}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
  }

  test('dev requests sign with Fnauth but never send Fnwb', () async {
    final requests = <http.Request>[];
    final client = await FlyNarwhalClient.create(
      SdkConfig(
        baseUrl: 'http://127.0.0.1:9',
        authCode: code,
        instanceId: instanceId,
        mode: SdkMode.dev,
        httpClient: recordingClient(requests),
      ),
    );

    expect(await client.server.getVersion(), '9.9.9');
    final headers = requests.single.headers;
    expect(headers['Fnauth'], isNotNull);
    expect(headers.containsKey('Fnwb'), isFalse);
    expect(headers['X-Fn-Instance-Id'], instanceId);
    expect(headers['Keyx'], isNotNull);
    client.close();
  });

  test('release requests carry Fnwb bound to the Fnauth values', () async {
    final requests = <http.Request>[];
    final signer = FakeSigner('0123456789abcdef0123456789abcdef');
    final client = await FlyNarwhalClient.create(
      SdkConfig(
        baseUrl: 'http://127.0.0.1:9',
        authCode: code,
        instanceId: instanceId,
        mode: SdkMode.release,
        whiteboxSigner: signer,
        httpClient: recordingClient(requests),
      ),
    );

    await client.server.getVersion();
    final headers = requests.single.headers;
    expect(headers['Fnwb'], 'v=2&sig=0123456789abcdef0123456789abcdef');
    final parts = Uri.splitQueryString(headers['Fnauth']!);
    final expected = buildFnwbMessage(
      method: 'GET',
      url: '/api/config/version',
      ts: parts['ts']!,
      nonce: parts['nonce']!,
      dataJsonMd5: buildDataJsonMd5(),
      instanceId: instanceId,
      fnauthSig: parts['sig']!,
    );
    expect(signer.messages, <String>[expected]);
    client.close();
  });

  test('media requests use Authx and never Fnauth/Fnwb', () async {
    final requests = <http.Request>[];
    final client = await FlyNarwhalClient.create(
      SdkConfig(
        baseUrl: 'http://127.0.0.1:9',
        authCode: code,
        token: 'test-token',
        mode: SdkMode.dev,
        httpClient: recordingClient(requests),
      ),
    );

    await client.media.mediaDbList();
    final request = requests.single;
    expect(request.headers['Authx'], isNotNull);
    expect(request.headers['Signx'], isNotNull);
    expect(request.headers['Authorization'], 'test-token');
    expect(request.headers['x-trim-client'], 'web');
    expect(request.headers.containsKey('Fnauth'), isFalse);
    expect(request.headers.containsKey('Fnwb'), isFalse);
    client.close();
  });

  test('release mode fails when the white-box library is missing', () async {
    await expectLater(
      FlyNarwhalClient.create(
        SdkConfig(
          baseUrl: 'http://127.0.0.1:9',
          authCode: code,
          mode: SdkMode.release,
          whiteboxPath: '/nonexistent/libfly_narwhal_wb.dylib',
          httpClient: MockClient((request) async => http.Response('', 200)),
        ),
      ),
      throwsA(isA<WhiteboxUnavailableException>()),
    );
  });

  test('missing FNK2 code fails /api requests with code 4101', () async {
    final client = await FlyNarwhalClient.create(
      SdkConfig(
        baseUrl: 'http://127.0.0.1:9',
        mode: SdkMode.dev,
        httpClient: MockClient((request) async => http.Response('', 200)),
      ),
    );
    await expectLater(
      client.server.getVersion(),
      throwsA(isA<UnsupportedAuthCodeException>()),
    );
    client.close();
  });

  test('encrypted JSON payloads are decoded before reaching models', () async {
    final fnk2 = Fnk2Code.tryParse(code)!;
    final signKey = await fnk2.deriveSignKey();
    final vector = vectors['responseDecrypt'] as Map<String, dynamic>;
    final keyx = decodeBase64UrlNoPadding(vector['keyxBase64Url'] as String);
    final transport = Transport(
      config: SdkConfig(baseUrl: 'http://127.0.0.1:9'),
      mode: SdkMode.dev,
      instanceId: instanceId,
      code: fnk2,
      signKey: signKey,
      signer: null,
      keyx: keyx,
      client: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'code': 0,
            'msg': 'ok',
            'data': vector['payloadBase64Url'],
            'encrypted': true,
            'success': true,
          }),
          200,
        ),
      ),
    );
    expect(await transport.get('/api/client/me'), <String, dynamic>{'a': 1});
    transport.close();
  });

  test('business errors map to typed exceptions', () async {
    final client = await FlyNarwhalClient.create(
      SdkConfig(
        baseUrl: 'http://127.0.0.1:9',
        authCode: code,
        mode: SdkMode.dev,
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode({'code': 4108, 'msg': 'build proof required'}),
            200,
          ),
        ),
      ),
    );
    await expectLater(
      client.server.getVersion(),
      throwsA(isA<BuildProofRequiredException>()),
    );
    client.close();
  });
}
