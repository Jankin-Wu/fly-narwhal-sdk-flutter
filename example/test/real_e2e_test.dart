import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

const _enabled = String.fromEnvironment('FLY_E2E');
const _serverBaseUrl = String.fromEnvironment('FLY_E2E_SERVER_BASE_URL');
const _authCode = String.fromEnvironment('FLY_E2E_AUTH_CODE');
const _instanceId = String.fromEnvironment('FLY_E2E_INSTANCE_ID');
const _episodeGuid = String.fromEnvironment('FLY_E2E_EPISODE_GUID');
const _mediaGuid = String.fromEnvironment('FLY_E2E_MEDIA_GUID');
const _mediaPath = String.fromEnvironment('FLY_E2E_MEDIA_PATH');
const _scanDir = String.fromEnvironment(
  'FLY_E2E_SCAN_DIR',
  defaultValue: '/tmp/flynarwhal-sdk-e2e-does-not-exist',
);
const _updateUrl = String.fromEnvironment(
  'FLY_E2E_UPDATE_URL',
  defaultValue: 'http://127.0.0.1:1/flynarwhal-sdk-e2e.bin',
);

/// Opt-in real-server test used by the release end-to-end run.
///
///   flutter test example/test/real_e2e_test.dart \
///     --dart-define=FLY_SDK_MODE=release \
///     --dart-define=FLY_E2E=1 \
///     --dart-define=FLY_E2E_SERVER_BASE_URL=... \
///     --dart-define=FLY_E2E_AUTH_CODE=... \
///     --dart-define=FLY_E2E_INSTANCE_ID=... \
///     --dart-define=FLY_E2E_MEDIA_GUID=... \
///     --dart-define=FLY_E2E_MEDIA_PATH=...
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

    await _exerciseThumbnailScan(client);
    await _exerciseThumbnails(client);
    await _exerciseDanmuSourceConfig(client);
    await _exerciseUpdateStream(client);
  }, skip: _enabled != '1', timeout: const Timeout(Duration(minutes: 12)));
}

Future<void> _exerciseThumbnailScan(FlyNarwhalClient client) async {
  final original = await client.analysis.getThumbnailScanConfig();
  // ignore: avoid_print
  print('scan-config enabled=${original.enabled} cron="${original.cron}" '
      'dirs=${original.dirs} state=${original.scanState}');

  final preview = await client.analysis.previewThumbnailCron(
    const ThumbnailCronPreviewRequest(cron: '0 0 3 * * ?', count: 3),
  );
  // ignore: avoid_print
  print('scan-preview valid=${preview.valid} nextRuns=${preview.nextRuns}');
  expect(preview.valid, isTrue);
  expect(preview.nextRuns, hasLength(3));

  try {
    final saved = await client.analysis.saveThumbnailScanConfig(
      ThumbnailScanConfigRequest(
        enabled: false,
        cron: '0 0 3 * * ?',
        dirs: <String>[_scanDir],
      ),
    );
    // ignore: avoid_print
    print('scan-save enabled=${saved.enabled} cron="${saved.cron}" '
        'dirs=${saved.dirs} cronValid=${saved.cronValid}');
    expect(saved.dirs, contains(_scanDir));

    final triggered = await client.analysis.triggerThumbnailScan();
    final runId = triggered.lastRunId;
    // ignore: avoid_print
    print('scan-trigger run=$runId status=${triggered.lastStatus} '
        'phase=${triggered.lastPhase}');
    expect(runId, isNotNull);

    var run = triggered;
    final deadline = DateTime.now().add(const Duration(minutes: 3));
    while (run.lastStatus == 'QUEUED' || run.lastStatus == 'RUNNING') {
      if (DateTime.now().isAfter(deadline)) {
        fail('scan run $runId did not finish in time');
      }
      await Future<void>.delayed(const Duration(seconds: 2));
      run = await client.analysis.thumbnailScanRun(runId!);
    }
    // ignore: avoid_print
    print('scan-run $runId status=${run.lastStatus} phase=${run.lastPhase} '
        'sourced=${run.lastSourcedCount} failed=${run.lastFailedCount} '
        'error=${run.lastError}');
    expect(run.lastStatus, anyOf('SUCCESS', 'FAILED'));

    final failures = await client.analysis.thumbnailScanRunFailures(runId!);
    // ignore: avoid_print
    print('scan-failures $runId count=${failures.length} '
        'kinds=${failures.map((failure) => failure.kind).toList()}');
    expect(
      failures.any(
        (failure) =>
            failure.kind == 'DIRECTORY' && failure.filePath == _scanDir,
      ),
      isTrue,
      reason: 'the deliberately missing scan dir must be reported',
    );
  } finally {
    final restored = await client.analysis.saveThumbnailScanConfig(
      ThumbnailScanConfigRequest(
        enabled: original.enabled,
        cron: original.cron,
        dirs: original.dirs,
      ),
    );
    // ignore: avoid_print
    print('scan-restore enabled=${restored.enabled} cron="${restored.cron}" '
        'dirs=${restored.dirs}');
  }
}

Future<void> _exerciseThumbnails(FlyNarwhalClient client) async {
  if (_mediaGuid.isEmpty || _mediaPath.isEmpty) {
    // ignore: avoid_print
    print('thumbnail tests skipped: FLY_E2E_MEDIA_GUID/PATH not provided');
    return;
  }

  final generated = await client.analysis.generateThumbnails(
    ThumbnailGenerateRequest(guid: _mediaGuid, filePath: _mediaPath),
  );
  // ignore: avoid_print
  print('thumbnail-generate status=${generated.status} '
      'generation=${generated.generation}');

  var status = generated;
  final deadline = DateTime.now().add(const Duration(minutes: 6));
  while (status.status != 'COMPLETED' && status.status != 'FAILED') {
    if (DateTime.now().isAfter(deadline)) {
      fail('thumbnail generation for $_mediaGuid did not finish in time');
    }
    await Future<void>.delayed(const Duration(seconds: 3));
    status = await client.analysis.thumbnailStatus(
      guid: _mediaGuid,
      filePath: _mediaPath,
    );
  }
  // ignore: avoid_print
  print('thumbnail-status status=${status.status} stale=${status.stale} '
      'generation=${status.generation} sheets=${status.sheetCount} '
      'tile=${status.tileCols}x${status.tileRows} error=${status.error}');
  expect(status.status, 'COMPLETED');
  expect(status.generation, isNotNull);

  final sprite = await client.analysis.thumbnailSprite(
    guid: _mediaGuid,
    index: 0,
    generation: status.generation!,
  );
  // ignore: avoid_print
  print('thumbnail-sprite bytes=${sprite.length} '
      'first=${sprite.take(4).toList()}');
  expect(sprite, isNotEmpty);
  expect(sprite.take(2).toList(), <int>[0xFF, 0xD8]);
}

Future<void> _exerciseDanmuSourceConfig(FlyNarwhalClient client) async {
  final original = await client.danmu.getSourceConfig();
  // ignore: avoid_print
  print('danmu-config dandan="${original.dandan.url}" '
      'enabled=${original.dandan.enabled} priority=${original.dandan.priority} '
      'fallback=${original.fallbackServers.length} '
      'account=${original.dandanAccount.appId.isEmpty ? "(empty)" : "(set)"} '
      'accountEnabled=${original.dandanAccount.enabled}');

  await client.danmu.saveDandanRelay(original.dandan);
  await client.danmu.saveDandanAccount(original.dandanAccount);
  // ignore: avoid_print
  print('danmu-save relay+account OK');

  await client.danmu.setDandanPreferred(officialPreferred: true);
  final preferred = await client.danmu.getSourceConfig();
  // ignore: avoid_print
  print('danmu-preferred account.priority=${preferred.dandanAccount.priority} '
      'relay.priority=${preferred.dandan.priority}');
  expect(preferred.dandanAccount.priority, 0);
  expect(preferred.dandan.priority, 1);

  final probe = await client.danmu.testDandanAccount(original.dandanAccount);
  // ignore: avoid_print
  print('danmu-account-test ok=${probe.ok} detail="${probe.detail}"');
  expect(probe.detail, isNotEmpty);

  const tempName = 'sdk-e2e-fallback';
  try {
    await client.danmu.saveFallbackServer(
      const DanmuFallbackServer(
        name: tempName,
        url: 'https://fallback.sdk-e2e.invalid',
        enabled: false,
      ),
    );
    final saved = (await client.danmu.getSourceConfig())
        .fallbackServers
        .where((server) => server.name == tempName)
        .toList();
    // ignore: avoid_print
    print(
        'danmu-fallback-save ids=${saved.map((server) => server.id).toList()}');
    expect(saved, hasLength(1));
    await client.danmu.deleteFallbackServer(saved.single.id!);
    final remaining = (await client.danmu.getSourceConfig())
        .fallbackServers
        .where((server) => server.name == tempName)
        .toList();
    // ignore: avoid_print
    print('danmu-fallback-delete remaining=$remaining');
    expect(remaining, isEmpty);
  } finally {
    final leftovers = (await client.danmu.getSourceConfig())
        .fallbackServers
        .where((server) => server.name == tempName);
    for (final server in leftovers) {
      await client.danmu.deleteFallbackServer(server.id!);
    }
  }
}

Future<void> _exerciseUpdateStream(FlyNarwhalClient client) async {
  final events = <String>[];
  Object? failure;
  try {
    await for (final event
        in client.server.startUpdate(downloadUrl: _updateUrl)) {
      events.add('${event.event}: ${event.data}');
      // ignore: avoid_print
      print('update-event ${event.event}: ${event.data}');
    }
  } catch (error) {
    failure = error;
    // ignore: avoid_print
    print('update-error $error');
  }
  expect(events, isNotEmpty, reason: 'the SSE connection must emit first');
  expect(events.first, startsWith('update_status:'));
  // With a connection-refused URL the server must emit an error event rather
  // than starting an update.
  expect(failure, isNotNull);
}
