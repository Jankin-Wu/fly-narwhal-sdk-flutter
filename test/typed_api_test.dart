import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'vectors_test.dart' show loadVectors;

void main() {
  final vectors = loadVectors();
  final code = vectors['fnk2']['code'] as String;
  const instanceId = 'macos-arm64-fn-0123456789abcdef';

  String ok(Object? data) => jsonEncode({
        'code': 0,
        'msg': 'ok',
        'data': data,
      });

  http.Client routingClient(
    List<http.Request> requests,
    Map<String, http.Response Function(http.Request)> routes,
  ) {
    return MockClient((request) async {
      requests.add(request);
      final handler = routes['${request.method} ${request.url.path}'];
      if (handler == null) {
        return http.Response(
          jsonEncode({'code': 404, 'msg': 'no route'}),
          200,
        );
      }
      return handler(request);
    });
  }

  Future<FlyNarwhalClient> clientFor(
    List<http.Request> requests,
    Map<String, http.Response Function(http.Request)> routes,
  ) {
    return FlyNarwhalClient.create(
      SdkConfig(
        serverBaseUrl: 'http://127.0.0.1:9',
        authCode: code,
        instanceId: instanceId,
        mode: SdkMode.dev,
        httpClient: routingClient(requests, routes),
      ),
    );
  }

  test('thumbnail generate/status/sprite use the typed surface', () async {
    final requests = <http.Request>[];
    final client = await clientFor(requests, {
      'POST ${ServerEndpoints.thumbnailsGenerate}': (request) => http.Response(
            ok({
              'guid': 'g-1',
              'status': 'QUEUED',
              'stale': false,
              'generation': 0,
            }),
            200,
          ),
      'GET ${ServerEndpoints.thumbnailsStatus}': (request) => http.Response(
            ok({
              'guid': 'g-1',
              'status': 'COMPLETED',
              'stale': false,
              'intervalMs': 10000,
              'thumbWidth': 320,
              'thumbHeight': 180,
              'tileCols': 5,
              'tileRows': 5,
              'sheetCount': 2,
              'durationMs': 5400000,
              'generation': 1,
            }),
            200,
          ),
      'GET ${ServerEndpoints.thumbnailsSprite}': (request) =>
          http.Response.bytes([0xFF, 0xD8, 0xFF, 0xE0], 200),
    });

    final generated = await client.analysis.generateThumbnails(
      const ThumbnailGenerateRequest(
        guid: 'g-1',
        filePath: '/media/show/e01.mkv',
        force: true,
      ),
    );
    expect(generated.status, 'QUEUED');
    final generateRequest = requests[0];
    expect(generateRequest.method, 'POST');
    expect(jsonDecode(generateRequest.body), {
      'guid': 'g-1',
      'file_path': '/media/show/e01.mkv',
      'force': true,
    });

    final status = await client.analysis.thumbnailStatus(
      guid: 'g-1',
      filePath: '/media/show/e01.mkv',
    );
    expect(status.isCompleted, isTrue);
    expect(status.sheetCount, 2);
    expect(status.generation, 1);
    expect(status.errorCode, isNull);
    final statusRequest = requests[1];
    expect(statusRequest.url.queryParameters, {
      'guid': 'g-1',
      'file_path': '/media/show/e01.mkv',
    });

    final sprite = await client.analysis.thumbnailSprite(
      guid: 'g-1',
      index: 0,
      generation: 1,
    );
    expect(sprite, [0xFF, 0xD8, 0xFF, 0xE0]);
    expect(requests[2].url.queryParameters, {
      'guid': 'g-1',
      'index': '0',
      'generation': '1',
    });
    client.close();
  });

  test('thumbnail scan config, trigger, runs, failures and cron preview',
      () async {
    final requests = <http.Request>[];
    final snapshot = {
      'enabled': true,
      'cron': '0 0 3 * * ?',
      'dirs': ['/media/tv'],
      'cronValid': true,
      'scanState': 'RUNNING',
      'scannedFiles': 12,
      'lastRunId': 77,
      'lastStatus': 'RUNNING',
      'lastPhase': 'GENERATING',
      'lastInaccessibleDirs': <String>[],
    };
    final client = await clientFor(requests, {
      'GET ${ServerEndpoints.thumbnailScanConfig}': (request) =>
          http.Response(ok(snapshot), 200),
      'POST ${ServerEndpoints.thumbnailScanConfig}': (request) =>
          http.Response(ok(snapshot), 200),
      'POST ${ServerEndpoints.thumbnailScanTrigger}': (request) =>
          http.Response(ok(snapshot), 200),
      'GET ${ServerEndpoints.thumbnailScanRun(77)}': (request) =>
          http.Response(ok(snapshot), 200),
      'GET ${ServerEndpoints.thumbnailScanRunFailures(77)}': (request) =>
          http.Response(
            ok([
              {
                'filePath': '/media/tv/e02.mkv',
                'error': 'ffmpeg failed',
                'kind': 'FILE',
              },
              {
                'filePath': '/media/missing',
                'error': 'access denied',
                'kind': 'DIRECTORY',
              },
            ]),
            200,
          ),
      'POST ${ServerEndpoints.thumbnailScanCronPreview}': (request) =>
          http.Response(
            ok({
              'valid': true,
              'nextRuns': [1000, 2000],
            }),
            200,
          ),
    });

    final config = await client.analysis.getThumbnailScanConfig();
    expect(config.enabled, isTrue);
    expect(config.dirs, ['/media/tv']);
    expect(config.isRunning, isTrue);
    expect(config.lastRunId, 77);

    final saved = await client.analysis.saveThumbnailScanConfig(
      const ThumbnailScanConfigRequest(
        enabled: true,
        cron: '0 0 3 * * ?',
        dirs: ['/media/tv'],
      ),
    );
    expect(saved.cron, '0 0 3 * * ?');
    expect(jsonDecode(requests[1].body), {
      'enabled': true,
      'cron': '0 0 3 * * ?',
      'dirs': ['/media/tv'],
    });

    final triggered = await client.analysis.triggerThumbnailScan(
      dirs: ['/media/tv'],
    );
    expect(triggered.lastRunId, 77);
    expect(jsonDecode(requests[2].body), {
      'dirs': ['/media/tv'],
    });

    final run = await client.analysis.thumbnailScanRun(77);
    expect(run.lastPhase, 'GENERATING');
    expect(requests[3].url.path, ServerEndpoints.thumbnailScanRun(77));

    final failures = await client.analysis.thumbnailScanRunFailures(77);
    expect(failures, hasLength(2));
    expect(failures[0].kind, 'FILE');
    expect(failures[1].kind, 'DIRECTORY');
    expect(failures[1].filePath, '/media/missing');

    final preview = await client.analysis.previewThumbnailCron(
      const ThumbnailCronPreviewRequest(cron: '0 0 3 * * ?', count: 2),
    );
    expect(preview.valid, isTrue);
    expect(preview.nextRuns, [1000, 2000]);
    expect(jsonDecode(requests[5].body), {
      'cron': '0 0 3 * * ?',
      'count': 2,
    });
    client.close();
  });

  test('trigger without directories sends an empty POST body', () async {
    final requests = <http.Request>[];
    final client = await clientFor(requests, {
      'POST ${ServerEndpoints.thumbnailScanTrigger}': (request) =>
          http.Response(
            ok({
              'enabled': false,
              'cron': '',
              'dirs': <String>[],
              'cronValid': false,
            }),
            200,
          ),
    });
    await client.analysis.triggerThumbnailScan();
    expect(requests.single.body, isEmpty);
    client.close();
  });

  test('danmu source config read and every save item', () async {
    final requests = <http.Request>[];
    const response = {
      'dandan': {
        'url': 'https://relay.example',
        'enabled': true,
        'priority': 0,
      },
      'fallback_servers': [
        {
          'id': 1,
          'name': 'backup',
          'url': 'https://b.example',
          'enabled': true
        },
      ],
      'dandan_account': {
        'app_id': 'app',
        'app_secret': 'secret',
        'enabled': false,
        'priority': 1,
      },
    };
    final client = await clientFor(requests, {
      'GET ${ServerEndpoints.danmuSourceConfig}': (request) =>
          http.Response(ok(response), 200),
      'POST ${ServerEndpoints.danmuSourceConfigDandan}': (request) =>
          http.Response(ok(null), 200),
      'POST ${ServerEndpoints.danmuSourceConfigFallback}': (request) =>
          http.Response(ok(null), 200),
      'DELETE ${ServerEndpoints.danmuSourceConfigFallback}/1': (request) =>
          http.Response(ok(null), 200),
      'POST ${ServerEndpoints.danmuSourceConfigDandanAccount}': (request) =>
          http.Response(ok(null), 200),
      'POST ${ServerEndpoints.danmuSourceConfigDandanPreferred}': (request) =>
          http.Response(ok(null), 200),
      'POST ${ServerEndpoints.danmuSourceConfigDandanAccountTest}': (request) =>
          http.Response(
            ok({'ok': true, 'detail': '弹弹play 官方服务连接成功'}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
    });

    final source = await client.danmu.getSourceConfig();
    expect(source.dandan.url, 'https://relay.example');
    expect(source.dandan.priority, 0);
    expect(source.fallbackServers.single.name, 'backup');
    expect(source.dandanAccount.appId, 'app');
    expect(source.dandanAccount.enabled, isFalse);

    await client.danmu.saveDandanRelay(
      const DanmuDandanConfig(
        url: 'https://relay.example',
        enabled: true,
        priority: 1,
      ),
    );
    expect(jsonDecode(requests[1].body), {
      'url': 'https://relay.example',
      'enabled': true,
      'priority': 1,
    });

    await client.danmu.saveFallbackServer(
      const DanmuFallbackServer(
        id: 1,
        name: 'backup',
        url: 'https://b.example',
        enabled: true,
      ),
    );
    expect(jsonDecode(requests[2].body), {
      'id': 1,
      'name': 'backup',
      'url': 'https://b.example',
      'enabled': true,
    });

    await client.danmu.deleteFallbackServer(1);
    expect(requests[3].method, 'DELETE');
    expect(
        requests[3].url.path, '${ServerEndpoints.danmuSourceConfigFallback}/1');

    await client.danmu.saveDandanAccount(
      const DanmuAccount(
        appId: 'app',
        appSecret: 'secret',
        enabled: true,
        priority: 0,
      ),
    );
    expect(jsonDecode(requests[4].body), {
      'app_id': 'app',
      'app_secret': 'secret',
      'enabled': true,
      'priority': 0,
    });

    await client.danmu.setDandanPreferred(officialPreferred: true);
    expect(jsonDecode(requests[5].body), {'official_preferred': true});

    final probe = await client.danmu.testDandanAccount(
      const DanmuAccount(appId: 'app', appSecret: 'secret'),
    );
    expect(probe.ok, isTrue);
    expect(probe.detail, '弹弹play 官方服务连接成功');
    expect(jsonDecode(requests[6].body), {
      'app_id': 'app',
      'app_secret': 'secret',
      'enabled': false,
    });
    client.close();
  });

  test('startUpdate streams progress events and throws on error', () async {
    final requests = <http.Request>[];
    final client = await clientFor(requests, {
      'POST ${ServerEndpoints.updateStart}': (request) => http.Response(
            'event: update_status\n'
            'data: Downloading update...\n'
            '\n'
            'event: update_start\n'
            'data: Update process started. Server will restart.\n'
            '\n',
            200,
            headers: {'content-type': 'text/event-stream'},
          ),
    });

    final events = await client.server
        .startUpdate(downloadUrl: 'https://invalid.example/update.bin')
        .toList();
    expect(events, hasLength(2));
    expect(events[0].event, 'update_status');
    expect(events[0].data, 'Downloading update...');
    expect(events[0].isStarted, isFalse);
    expect(events[1].event, 'update_start');
    expect(events[1].isStarted, isTrue);
    expect(jsonDecode(requests.single.body), {
      'downloadUrl': 'https://invalid.example/update.bin',
    });
    client.close();
  });

  test('startUpdate surfaces an SSE error event as an exception', () async {
    final requests = <http.Request>[];
    final client = await clientFor(requests, {
      'POST ${ServerEndpoints.updateStart}': (request) => http.Response(
            'event: update_status\n'
            'data: Downloading update...\n'
            '\n'
            'event: error\n'
            'data: Update failed: connection refused\n'
            '\n',
            200,
            headers: {'content-type': 'text/event-stream'},
          ),
    });

    await expectLater(
      client.server
          .startUpdate(downloadUrl: 'https://invalid.example/update.bin')
          .toList(),
      throwsA(
        isA<FlyNarwhalException>().having(
          (error) => error.message,
          'message',
          contains('connection refused'),
        ),
      ),
    );
    client.close();
  });
}
