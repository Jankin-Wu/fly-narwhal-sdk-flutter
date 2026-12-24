import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';
import 'package:flynarwhal_sdk_example/main.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String get _vectorCode {
  final vectors = jsonDecode(
    File('../conformance/vectors.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  return (vectors['fnk2'] as Map<String, dynamic>)['code'] as String;
}

void main() {
  testWidgets('demo page renders', (WidgetTester tester) async {
    await tester.pumpWidget(const DemoApp());
    expect(find.textContaining('FlyNarwhal SDK Demo'), findsOneWidget);
    expect(find.text('Version'), findsOneWidget);
  });

  testWidgets('version uses release worker and reset closes client', (
    tester,
  ) async {
    final requests = <http.Request>[];
    FlyNarwhalClient? created;
    await tester.pumpWidget(
      DemoApp(
        createClient: (config) async {
          created = await FlyNarwhalClient.create(
            SdkConfig(
              serverBaseUrl: config.serverBaseUrl,
              authCode: _vectorCode,
              instanceId: 'test-instance',
              mode: SdkMode.release,
              httpClient: MockClient((request) async {
                requests.add(request);
                return http.Response(
                  '{"code":0,"msg":"ok","data":"1.2.3"}',
                  200,
                );
              }),
            ),
          );
          return created!;
        },
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Version'));
      for (var i = 0; i < 100 && requests.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      // Allow the response and UI completion to run in the real async zone.
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pumpAndSettle();
    expect(
      requests.single.headers['Fnwb'],
      matches(RegExp(r'^v=2&sig=[0-9a-f]{32}$')),
    );
    expect(find.textContaining('version OK'), findsOneWidget);
    await tester.tap(find.text('Reset client'));
    await tester.pump();
    await expectLater(created!.server.getVersion(), throwsStateError);
  });

  for (final reset in [true, false]) {
    testWidgets(
      'pending client creation is closed after ${reset ? 'reset' : 'dispose'}',
      (tester) async {
        final gate = Completer<FlyNarwhalClient>();
        final client = await FlyNarwhalClient.create(
          SdkConfig(
            serverBaseUrl: 'http://127.0.0.1:9',
            authCode: _vectorCode,
            instanceId: 'test-instance',
            mode: SdkMode.dev,
            httpClient: MockClient((_) async => http.Response('', 200)),
          ),
        );
        await tester.pumpWidget(DemoApp(createClient: (_) => gate.future));
        await tester.tap(find.text('Version'));
        await tester.pump();
        if (reset) {
          await tester.tap(find.text('Reset client'));
          await tester.pump();
        } else {
          await tester.pumpWidget(const SizedBox());
        }
        gate.complete(client);
        await tester.pump();
        await expectLater(client.server.getVersion(), throwsStateError);
      },
    );
  }
}
