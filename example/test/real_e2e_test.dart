import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

const _enabled = String.fromEnvironment('FLY_E2E');
const _baseUrl = String.fromEnvironment('FLY_E2E_BASE_URL');
const _serverBaseUrl = String.fromEnvironment('FLY_E2E_SERVER_BASE_URL');
const _authCode = String.fromEnvironment('FLY_E2E_AUTH_CODE');
const _token = String.fromEnvironment('FLY_E2E_TOKEN');
const _instanceId = String.fromEnvironment('FLY_E2E_INSTANCE_ID');

/// Opt-in real-server test used by the release end-to-end run.
///
///   flutter test test/real_e2e_test.dart \
///     --dart-define=FLY_SDK_MODE=release \
///     --dart-define=FLY_E2E=1 \
///     --dart-define=FLY_E2E_BASE_URL=... \
///     --dart-define=FLY_E2E_SERVER_BASE_URL=... \
///     --dart-define=FLY_E2E_AUTH_CODE=... \
///     --dart-define=FLY_E2E_TOKEN=... \
///     --dart-define=FLY_E2E_INSTANCE_ID=...
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // flutter_test installs a fake HttpClient that answers every request with
  // 400; this test intentionally talks to a real server.
  HttpOverrides.global = null;

  test('real server end-to-end (release)', () async {
    final client = await FlyNarwhalClient.create(
      SdkConfig(
        baseUrl: _baseUrl,
        serverBaseUrl: _serverBaseUrl,
        authCode: _authCode,
        token: _token,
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

    final libraries = await client.media.mediaDbList();
    // ignore: avoid_print
    print('libraries=${libraries.length}');
    expect(libraries, isNotEmpty);

    final library = libraries.firstWhere(
      (db) => db.title == '示例视频',
      orElse: () => libraries.first,
    );
    final items = await client.media.itemList(
      ItemListQuery(ancestorGuid: library.guid, pageSize: 10),
    );
    // ignore: avoid_print
    print('items=${items.total} in ${library.title}');
    expect(items.list, isNotEmpty);

    final item = items.list.firstWhere(
      (candidate) => candidate.type == 'Video',
      orElse: () => items.list.first,
    );

    final playInfo = await client.media.playInfo(
      itemGuid: item.guid,
      mediaGuid: library.guid,
    );
    // ignore: avoid_print
    print(
        'playInfo=${playInfo?.type} ${playInfo?.videoGuid} ${playInfo?.mediaGuid}');
    expect(playInfo, isNotNull);
    expect(playInfo!.videoGuid, isNotEmpty);

    final streams = await client.media.streamList(item.guid);
    // ignore: avoid_print
    print('streams=${streams?.videoStreams.length} video '
        '${streams?.audioStreams.length} audio');
    expect(streams, isNotNull);
    expect(streams!.videoStreams, isNotEmpty);

    final video = streams.videoStreams.first;
    final audio = streams.audioStreams.first;
    final play = await client.media.playVideo(
      PlayPlayRequest(
        mediaGuid: video.mediaGuid,
        videoGuid: video.guid,
        videoEncoder: 'h264',
        resolution: video.resolutionType,
        bitrate: video.bps,
        audioGuid: audio.guid,
      ),
    );
    // ignore: avoid_print
    print('playLink=${play.playLink}');
    expect(play.playLink, isNotEmpty);
    addTearDown(
      () => client.media.request(
        '/v/api/v1/media/p',
        method: 'POST',
        body: {
          'req': 'media.quit',
          'reqid': DateTime.now().millisecondsSinceEpoch.toString(),
          'playLink': play.playLink,
        },
      ),
    );
  }, skip: _enabled != '1');
}
