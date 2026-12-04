import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

const _enabled = String.fromEnvironment('FLY_E2E');
const _serverBaseUrl = String.fromEnvironment('FLY_E2E_SERVER_BASE_URL');
const _authCode = String.fromEnvironment('FLY_E2E_AUTH_CODE');
const _episodeGuid = String.fromEnvironment('FLY_E2E_EPISODE_GUID');
const _instanceId = String.fromEnvironment('FLY_E2E_INSTANCE_ID');

/// Opt-in real-server test used by the release end-to-end run.
///
///   flutter test test/real_e2e_test.dart \
///     --dart-define=FLY_SDK_MODE=release \
///     --dart-define=FLY_E2E=1 \
///     --dart-define=FLY_E2E_SERVER_BASE_URL=... \
///     --dart-define=FLY_E2E_AUTH_CODE=... \
///     --dart-define=FLY_E2E_INSTANCE_ID=...
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // flutter_test installs a fake HttpClient that answers every request with
  // 400; this test intentionally talks to a real server.
  HttpOverrides.global = null;

  test('real FlyNarwhal server end-to-end (release)', () async {
    final client = await FlyNarwhalClient.create(
      SdkConfig(
        serverBaseUrl: _serverBaseUrl,
        authCode: _authCode,
        instanceId: _instanceId,
        mode: SdkMode.release,
      ),
    );
    addTearDown(client.close);

    final version = await client.server.getVersion();
    // ignore: avoid_print
    print('version=$version');
    expect(version, isNotEmpty);

    final activated = await client.server.activate(
      instanceLabel: 'flutter-sdk-e2e',
    );
    // ignore: avoid_print
    print('activate=${activated.status} ${activated.boundInstanceId}');
    expect(activated.status, isNotEmpty);

    final me = await client.server.me();
    // ignore: avoid_print
    print('me=${me.name} ${me.status} ${me.boundInstanceId}');
    expect(me.status, isNotEmpty);

    final hardware = await client.analysis.hardwareAcceleration();
    // ignore: avoid_print
    print('hardware.resolvedGpu=${hardware.resolvedGpu} '
        'devices=${hardware.devices.length}');
    expect(hardware.resolvedGpu, isNotEmpty);

    if (_episodeGuid.isNotEmpty) {
      final segments = await client.analysis.segments(_episodeGuid);
      // ignore: avoid_print
      print('segments intro=${segments.intro?.start} '
          'credits=${segments.credits?.start}');
    }
  }, skip: _enabled != '1');
}
