import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'vectors_test.dart' show loadVectors;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const compiledMode = String.fromEnvironment(
    'FLY_SDK_MODE',
    defaultValue: 'release',
  );

  test(
    'release white-box signer loads and produces a real Fnwb header',
    () async {
      if (compiledMode != 'release') {
        // CI runs dev; release only loads the white-box library.
        return;
      }
      final requests = <http.Request>[];
      final client = await FlyNarwhalClient.create(
        SdkConfig(
          serverBaseUrl: 'http://127.0.0.1:9',
          authCode: loadVectors()['fnk2']['code'] as String,
          mode: SdkMode.release,
          httpClient: MockClient((request) async {
            requests.add(request);
            return http.Response(
              jsonEncode({'code': 0, 'msg': 'ok', 'data': '1.2.3'}),
              200,
            );
          }),
        ),
      );
      addTearDown(client.close);
      await Future.wait(List.generate(8, (_) => client.server.getVersion()));
      expect(requests, hasLength(8));
      for (final request in requests) {
        expect(
          request.headers['Fnwb'],
          matches(RegExp(r'^v=2&sig=[0-9a-f]{32}$')),
        );
      }
      client.close();
      await expectLater(client.server.getVersion(), throwsStateError);
    },
  );
}
