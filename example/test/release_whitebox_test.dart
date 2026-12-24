import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Confirms the demo build can load the bundled white-box library in release
/// mode. Dev builds carry no library and are skipped.
void main() {
  const mode = String.fromEnvironment('FLY_SDK_MODE', defaultValue: 'release');

  test('demo bundle loads the white-box signer', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (mode != 'release') return;
    final signatures = <String>[];
    final client = await FlyNarwhalClient.create(
      SdkConfig(
        serverBaseUrl: 'http://127.0.0.1:9',
        authCode: 'FNK2_${base64Url.encode(List<int>.filled(32, 0))}',
        instanceId: 'demo-test',
        mode: SdkMode.release,
        httpClient: MockClient((request) async {
          signatures.add(request.headers['Fnwb'] ?? '');
          return http.Response('{"code":0,"msg":"ok","data":"1.2.3"}', 200);
        }),
      ),
    );
    addTearDown(client.close);
    expect(
      await Future.wait(List.generate(8, (_) => client.server.getVersion())),
      everyElement('1.2.3'),
    );
    expect(signatures, hasLength(8));
    for (final signature in signatures) {
      expect(signature, matches(RegExp(r'^v=2&sig=[0-9a-f]{32}$')));
    }
    client.close();
    await expectLater(client.server.getVersion(), throwsStateError);
  });
}
