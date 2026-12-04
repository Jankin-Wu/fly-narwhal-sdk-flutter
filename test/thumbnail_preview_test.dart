import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ThumbnailStatus readyStatus({
    int generation = 1,
    int intervalMs = 1000,
    int durationMs = 4000,
    int sheetCount = 1,
    String state = 'COMPLETED',
    bool stale = false,
  }) {
    return ThumbnailStatus.fromJson({
      'guid': 'g',
      'status': state,
      'stale': stale,
      'intervalMs': intervalMs,
      'thumbWidth': 100,
      'thumbHeight': 50,
      'tileCols': 2,
      'tileRows': 2,
      'sheetCount': sheetCount,
      'durationMs': durationMs,
      'generation': generation,
    });
  }

  test('layout maps frames, clamps past-duration times and rejects negatives',
      () {
    final status = readyStatus();
    expect(ThumbnailLayout.isReady(status), isTrue);
    expect(ThumbnailLayout.totalFrames(status), 4);
    expect(ThumbnailLayout.frameAt(status, -1), isNull);
    expect(
      ThumbnailLayout.frameAt(status, 0)!.frameIndex,
      0,
    );
    expect(ThumbnailLayout.frameAt(status, 999)!.col, 0);
    expect(ThumbnailLayout.frameAt(status, 1000)!.col, 1);
    final last = ThumbnailLayout.frameAt(status, 999999)!;
    expect(last.frameIndex, 3);
    expect(last.row, 1);
    expect(last.x, 100);
    expect(last.y, 50);
    expect(ThumbnailLayout.frameAt(readyStatus(stale: true), 0), isNull);
    expect(
      ThumbnailLayout.frameAt(readyStatus(generation: 0), 0),
      isNull,
    );
  });

  test('returns a cropped PNG and serves repeats from memory', () async {
    final cacheDir = await Directory.systemTemp.createTemp('fn_thumb_memory_');
    addTearDown(() => cacheDir.delete(recursive: true));
    final sheet = await _makeSheet();
    final source = FakeSource(
      statuses: [readyStatus()],
      sheetBytes: sheet,
    );
    final service = ThumbnailPreviewService(
      source,
      config: ThumbnailPreviewConfig(
        cacheDir: cacheDir,
        prefetchAdjacentSheets: false,
        pollInterval: const Duration(milliseconds: 5),
        generationTimeout: const Duration(milliseconds: 200),
      ),
    );
    addTearDown(service.dispose);

    // 1000ms → frame 1 → green cell (col 1, row 0).
    final green = await service.getThumbnail(
      guid: 'g',
      filePath: '/media/movie.mkv',
      timestampMs: 1000,
    );
    expect(green, isNotNull);
    final greenPixel = await _centerPixel(green!);
    _expectColor(greenPixel, 0x00, 0xFF, 0x00);

    final repeat = await service.getThumbnail(
      guid: 'g',
      filePath: '/media/movie.mkv',
      timestampMs: 1500,
    );
    expect(repeat, isNotNull);

    // 2000ms → frame 2 → blue cell (col 0, row 1), same sheet.
    final blue = await service.getThumbnail(
      guid: 'g',
      filePath: '/media/movie.mkv',
      timestampMs: 2000,
    );
    expect(blue, isNotNull);
    final bluePixel = await _centerPixel(blue!);
    _expectColor(bluePixel, 0x00, 0x00, 0xFF);

    expect(source.statusCalls, 1, reason: 'status is cached per guid');
    expect(source.spriteCalls, 1, reason: 'decoded sheet is reused');
    expect(source.lastStatusFilePath, '/media/movie.mkv');
  });

  test('disk cache survives a new service and a failing sprite loader',
      () async {
    final cacheDir = await Directory.systemTemp.createTemp('fn_thumb_disk_');
    addTearDown(() => cacheDir.delete(recursive: true));
    final sheet = await _makeSheet();
    final first = FakeSource(statuses: [readyStatus()], sheetBytes: sheet);
    final serviceOne = ThumbnailPreviewService(
      first,
      config: ThumbnailPreviewConfig(
        cacheDir: cacheDir,
        prefetchAdjacentSheets: false,
      ),
    );
    addTearDown(serviceOne.dispose);
    expect(
      await serviceOne.getThumbnail(
        guid: 'g',
        filePath: '/media/movie.mkv',
        timestampMs: 0,
      ),
      isNotNull,
    );
    expect(first.spriteCalls, 1);
    final files = cacheDir.listSync().whereType<File>().toList();
    expect(files, hasLength(1));
    expect(files.single.path, endsWith('_g1_0.jpg'));

    final second = FakeSource(
      statuses: [readyStatus()],
      sheetBytes: sheet,
      failSprites: true,
    );
    final serviceTwo = ThumbnailPreviewService(
      second,
      config: ThumbnailPreviewConfig(
        cacheDir: cacheDir,
        prefetchAdjacentSheets: false,
      ),
    );
    addTearDown(serviceTwo.dispose);
    final bytes = await serviceTwo.getThumbnail(
      guid: 'g',
      filePath: '/media/movie.mkv',
      timestampMs: 0,
    );
    expect(bytes, isNotNull);
    expect(second.spriteCalls, 0, reason: 'disk hit must skip the network');
  });

  test('generation change misses the old disk and memory entries', () async {
    final cacheDir =
        await Directory.systemTemp.createTemp('fn_thumb_generation_');
    addTearDown(() => cacheDir.delete(recursive: true));
    final sheet = await _makeSheet();
    final source = FakeSource(
      statuses: [readyStatus(generation: 1)],
      sheetBytes: sheet,
    );
    final service = ThumbnailPreviewService(
      source,
      config: ThumbnailPreviewConfig(
        cacheDir: cacheDir,
        prefetchAdjacentSheets: false,
      ),
    );
    addTearDown(service.dispose);
    expect(
      await service.getThumbnail(
        guid: 'g',
        filePath: '/media/movie.mkv',
        timestampMs: 0,
      ),
      isNotNull,
    );
    expect(source.spriteCalls, 1);

    source.statuses
      ..clear()
      ..add(readyStatus(generation: 2));
    service.invalidate(guid: 'g');
    expect(
      await service.getThumbnail(
        guid: 'g',
        filePath: '/media/movie.mkv',
        timestampMs: 0,
      ),
      isNotNull,
    );
    expect(source.spriteCalls, 2, reason: 'generation 2 must refetch');
    final names = cacheDir
        .listSync()
        .whereType<File>()
        .map((file) => file.uri.pathSegments.last)
        .toList();
    expect(names.any((name) => name.endsWith('_g1_0.jpg')), isTrue);
    expect(names.any((name) => name.endsWith('_g2_0.jpg')), isTrue);

    await service.clearCache(guid: 'g');
    expect(cacheDir.listSync().whereType<File>(), isEmpty);
  });

  test('NONE status triggers generation and polls until ready', () async {
    final cacheDir = await Directory.systemTemp.createTemp('fn_thumb_poll_');
    addTearDown(() => cacheDir.delete(recursive: true));
    final sheet = await _makeSheet();
    final source = FakeSource(
      statuses: [
        readyStatus(state: 'NONE'),
        readyStatus(state: 'PENDING'),
        readyStatus(state: 'IN_PROGRESS'),
        readyStatus(),
      ],
      generated: readyStatus(state: 'PENDING'),
      sheetBytes: sheet,
    );
    final service = ThumbnailPreviewService(
      source,
      config: ThumbnailPreviewConfig(
        cacheDir: cacheDir,
        prefetchAdjacentSheets: false,
        pollInterval: const Duration(milliseconds: 5),
        generationTimeout: const Duration(milliseconds: 500),
      ),
    );
    addTearDown(service.dispose);

    final bytes = await service.getThumbnail(
      guid: 'g',
      filePath: '/media/movie.mkv',
      timestampMs: 0,
    );
    expect(bytes, isNotNull);
    expect(source.generateCalls, 1);
    expect(source.lastGeneratedFilePath, '/media/movie.mkv');
    expect(source.statusCalls, greaterThanOrEqualTo(4));
  });

  test('concurrent calls share one in-flight sheet load', () async {
    final cacheDir =
        await Directory.systemTemp.createTemp('fn_thumb_inflight_');
    addTearDown(() => cacheDir.delete(recursive: true));
    final sheet = await _makeSheet();
    final blocker = Completer<Uint8List>();
    final source = FakeSource(
      statuses: [readyStatus()],
      sheetLoader: (_, __, ___) => blocker.future,
    );
    final service = ThumbnailPreviewService(
      source,
      config: ThumbnailPreviewConfig(
        cacheDir: cacheDir,
        prefetchAdjacentSheets: false,
      ),
    );
    addTearDown(service.dispose);

    final first = service.getThumbnail(
      guid: 'g',
      filePath: '/media/movie.mkv',
      timestampMs: 0,
    );
    final second = service.getThumbnail(
      guid: 'g',
      filePath: '/media/movie.mkv',
      timestampMs: 1000,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(source.spriteCalls, 1);
    blocker.complete(sheet);
    expect(await first, isNotNull);
    expect(await second, isNotNull);
    expect(source.spriteCalls, 1);
  });

  test('prefetches adjacent sheets in the background', () async {
    final cacheDir =
        await Directory.systemTemp.createTemp('fn_thumb_prefetch_');
    addTearDown(() => cacheDir.delete(recursive: true));
    final sheet = await _makeSheet();
    final source = FakeSource(
      statuses: [readyStatus(sheetCount: 2)],
      sheetBytes: sheet,
    );
    final service = ThumbnailPreviewService(
      source,
      config: ThumbnailPreviewConfig(cacheDir: cacheDir),
    );
    addTearDown(service.dispose);

    await service.getThumbnail(
      guid: 'g',
      filePath: '/media/movie.mkv',
      timestampMs: 0,
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(source.spriteKeys, contains('g#0'));
    expect(source.spriteKeys, contains('g#1'));
  });

  test('all failures degrade to null unless throwOnUnavailable is set',
      () async {
    final cacheDir = await Directory.systemTemp.createTemp('fn_thumb_failure_');
    addTearDown(() => cacheDir.delete(recursive: true));
    final service = ThumbnailPreviewService(
      FakeSource(statuses: [Exception('status failed')]),
      config: ThumbnailPreviewConfig(cacheDir: cacheDir),
    );
    addTearDown(service.dispose);

    expect(
      await service.getThumbnail(
        guid: 'g',
        filePath: '/media/movie.mkv',
        timestampMs: 0,
      ),
      isNull,
    );
    await expectLater(
      service.getThumbnail(
        guid: 'g',
        filePath: '/media/movie.mkv',
        timestampMs: 0,
        throwOnUnavailable: true,
      ),
      throwsA(isA<ThumbnailPreviewUnavailableException>()),
    );

    final badSheet = ThumbnailPreviewService(
      FakeSource(
        statuses: [readyStatus()],
        sheetBytes: Uint8List.fromList([1, 2, 3, 4]),
      ),
      config: ThumbnailPreviewConfig(
        cacheDir: cacheDir,
        decodeTimeout: const Duration(milliseconds: 50),
      ),
    );
    addTearDown(badSheet.dispose);
    expect(
      await badSheet.getThumbnail(
        guid: 'g',
        filePath: '/media/movie.mkv',
        timestampMs: 0,
      ),
      isNull,
    );
  });
}

class FakeSource implements ThumbnailPreviewSource {
  FakeSource({
    required this.statuses,
    this.generated,
    this.sheetBytes,
    this.sheetLoader,
    this.failSprites = false,
  });

  final List<Object> statuses;
  final ThumbnailStatus? generated;
  final Uint8List? sheetBytes;
  final Future<Uint8List> Function(String guid, int index, int generation)?
      sheetLoader;
  final bool failSprites;

  int statusCalls = 0;
  int generateCalls = 0;
  int spriteCalls = 0;
  int _statusIndex = 0;
  String? lastStatusFilePath;
  String? lastGeneratedFilePath;
  final List<String> spriteKeys = [];

  @override
  Future<ThumbnailStatus> thumbnailStatus({
    required String guid,
    String? filePath,
  }) async {
    statusCalls++;
    lastStatusFilePath = filePath;
    final index =
        _statusIndex < statuses.length ? _statusIndex : statuses.length - 1;
    _statusIndex++;
    final response = statuses[index];
    if (response is Exception) throw response;
    return response as ThumbnailStatus;
  }

  @override
  Future<ThumbnailStatus> generateThumbnails(
    ThumbnailGenerateRequest request,
  ) async {
    generateCalls++;
    lastGeneratedFilePath = request.filePath;
    final response = generated;
    if (response == null) throw StateError('no generated status');
    return response;
  }

  @override
  Future<Uint8List> thumbnailSprite({
    required String guid,
    required int index,
    required int generation,
  }) {
    spriteCalls++;
    spriteKeys.add('$guid#$index');
    if (failSprites) throw StateError('sprite failed');
    final loader = sheetLoader;
    if (loader != null) return loader(guid, index, generation);
    final bytes = sheetBytes;
    if (bytes == null) throw StateError('no sheet bytes');
    return Future.value(bytes);
  }
}

Future<Uint8List> _makeSheet() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  void cell(int col, int row, int color) {
    canvas.drawRect(
      ui.Rect.fromLTWH(
        col * 100.0,
        row * 50.0,
        100,
        50,
      ),
      ui.Paint()..color = ui.Color(color),
    );
  }

  cell(0, 0, 0xFFFF0000);
  cell(1, 0, 0xFF00FF00);
  cell(0, 1, 0xFF0000FF);
  cell(1, 1, 0xFFFFFF00);
  final picture = recorder.endRecording();
  final image = await picture.toImage(200, 100);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

Future<List<int>> _centerPixel(Uint8List png) async {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromList(png, completer.complete);
  final image = await completer.future;
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final width = image.width;
  final height = image.height;
  final offset = ((height ~/ 2) * width + (width ~/ 2)) * 4;
  final bytes = data!.buffer.asUint8List();
  final pixel = bytes.sublist(offset, offset + 4);
  image.dispose();
  return pixel;
}

void _expectColor(List<int> pixel, int red, int green, int blue) {
  expect(pixel[0], closeTo(red, 2));
  expect(pixel[1], closeTo(green, 2));
  expect(pixel[2], closeTo(blue, 2));
  expect(pixel[3], 255);
}
