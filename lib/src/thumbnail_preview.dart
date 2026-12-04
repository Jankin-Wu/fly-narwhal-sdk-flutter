import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'models/thumbnails.dart';

/// The low-level thumbnail calls the preview service needs.
///
/// [AnalysisApi] implements this, and tests can supply a small fake.
abstract interface class ThumbnailPreviewSource {
  Future<ThumbnailStatus> thumbnailStatus({
    required String guid,
    String? filePath,
  });

  Future<ThumbnailStatus> generateThumbnails(
    ThumbnailGenerateRequest request,
  );

  Future<Uint8List> thumbnailSprite({
    required String guid,
    required int index,
    required int generation,
  });
}

/// One frame's position inside a sprite sheet.
class ThumbnailFrame {
  const ThumbnailFrame({
    required this.frameIndex,
    required this.sheetIndex,
    required this.col,
    required this.row,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final int frameIndex;
  final int sheetIndex;
  final int col;
  final int row;
  final int x;
  final int y;
  final int width;
  final int height;

  ui.Rect get srcRect => ui.Rect.fromLTWH(
        x.toDouble(),
        y.toDouble(),
        width.toDouble(),
        height.toDouble(),
      );
}

/// Pure mapping from a server status to addressable sprite frames.
class ThumbnailLayout {
  const ThumbnailLayout._();

  static bool isReady(ThumbnailStatus status) {
    return status.status == 'COMPLETED' &&
        !status.stale &&
        status.intervalMs != null &&
        status.intervalMs! > 0 &&
        status.thumbWidth != null &&
        status.thumbWidth! > 0 &&
        status.thumbHeight != null &&
        status.thumbHeight! > 0 &&
        status.tileCols != null &&
        status.tileCols! > 0 &&
        status.tileRows != null &&
        status.tileRows! > 0 &&
        status.sheetCount != null &&
        status.sheetCount! > 0 &&
        status.generation != null &&
        status.generation! > 0;
  }

  static int totalFrames(ThumbnailStatus status) {
    if (!isReady(status)) return 0;
    final capacity = status.sheetCount! * status.tileCols! * status.tileRows!;
    final interval = status.intervalMs!;
    final duration = status.durationMs ?? 0;
    final fromDuration = (duration + interval - 1) ~/ interval;
    final frames = capacity < fromDuration ? capacity : fromDuration;
    return frames < 1 ? 1 : frames;
  }

  /// Returns null for unavailable metadata or a negative timestamp. Times past
  /// the media are clamped to the last real frame so no empty cell is read.
  static ThumbnailFrame? frameAt(ThumbnailStatus status, int timestampMs) {
    if (!isReady(status) || timestampMs < 0) return null;
    final frames = totalFrames(status);
    if (frames <= 0) return null;
    final frameIndex = timestampMs ~/ status.intervalMs! < frames - 1
        ? timestampMs ~/ status.intervalMs!
        : frames - 1;
    final perSheet = status.tileCols! * status.tileRows!;
    final sheet = frameIndex ~/ perSheet;
    final cell = frameIndex % perSheet;
    final col = cell % status.tileCols!;
    final row = cell ~/ status.tileCols!;
    return ThumbnailFrame(
      frameIndex: frameIndex,
      sheetIndex: sheet,
      col: col,
      row: row,
      x: col * status.thumbWidth!,
      y: row * status.thumbHeight!,
      width: status.thumbWidth!,
      height: status.thumbHeight!,
    );
  }
}

/// Tunable cache and polling behavior for [ThumbnailPreviewService].
class ThumbnailPreviewConfig {
  const ThumbnailPreviewConfig({
    this.cacheDir,
    this.maxDiskBytes = 500 * 1024 * 1024,
    this.maxMemorySheets = 4,
    this.pollInterval = const Duration(seconds: 1),
    this.generationTimeout = const Duration(seconds: 60),
    this.decodeTimeout = const Duration(seconds: 5),
    this.prefetchAdjacentSheets = true,
  });

  /// Override the on-disk cache directory. Defaults to
  /// `<application support>/thumbnail_sprites`.
  final Directory? cacheDir;

  /// Total sprite-sheet bytes kept on disk; least recently modified first.
  final int maxDiskBytes;

  /// Decoded sheets kept in memory. A 3200x1800 sheet is roughly 23MB RGBA.
  final int maxMemorySheets;

  final Duration pollInterval;
  final Duration generationTimeout;
  final Duration decodeTimeout;

  /// Warm the sheets on both sides of the one just served.
  final bool prefetchAdjacentSheets;
}

/// Thrown only when `throwOnUnavailable` is requested and no frame can be
/// produced. Normal calls resolve to null instead.
class ThumbnailPreviewUnavailableException implements Exception {
  const ThumbnailPreviewUnavailableException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => 'ThumbnailPreviewUnavailableException: $message';
}

/// Ready-to-use hover thumbnails for one FlyNarwhal media guid.
///
/// A call resolves the task status (with `filePath`, so scan-generated sprites
/// can be adopted), triggers generation when needed, polls until the task is
/// ready, maps the timestamp to a sheet cell, and returns that cell as PNG.
class ThumbnailPreviewService {
  ThumbnailPreviewService(
    this._source, {
    ThumbnailPreviewConfig config = const ThumbnailPreviewConfig(),
  }) : _config = config;

  static const String _cacheDirectoryName = 'thumbnail_sprites';

  final ThumbnailPreviewSource _source;
  final ThumbnailPreviewConfig _config;

  final Map<String, ThumbnailStatus> _readyMetadata = {};
  final Map<String, Future<ThumbnailStatus?>> _statusInFlight = {};
  final Map<String, int> _tokens = {};
  final Set<String> _failedSheets = {};
  final Map<String, Future<ui.Image?>> _sheetInFlight = {};
  final Map<String, Future<Uint8List?>> _cropInFlight = {};
  final LinkedHashMap<String, ui.Image> _decodedSheets =
      LinkedHashMap<String, ui.Image>();
  final Set<String> _sheetsInUse = {};
  final List<ui.Image> _deferredDisposals = [];

  Future<Directory?>? _cacheDirectoryFuture;

  Future<Directory?> _cacheDir() {
    final provided = _config.cacheDir;
    if (provided != null) return Future.value(provided);
    return _cacheDirectoryFuture ??= _resolveCacheDirectory();
  }

  Future<Directory?> _resolveCacheDirectory() async {
    try {
      final support = await getApplicationSupportDirectory();
      final directory = Directory(p.join(support.path, _cacheDirectoryName));
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }
      return directory;
    } on Object {
      return null;
    }
  }

  /// Returns the cropped frame at [timestampMs] as PNG bytes, or null when the
  /// task cannot be prepared, the sheet cannot be fetched/decoded, or the I/O
  /// or network fails. Set [throwOnUnavailable] to get an exception instead.
  Future<Uint8List?> getThumbnail({
    required String guid,
    required String filePath,
    required int timestampMs,
    bool throwOnUnavailable = false,
  }) async {
    try {
      final result = await _getThumbnail(guid, filePath, timestampMs);
      if (result == null && throwOnUnavailable) {
        throw const ThumbnailPreviewUnavailableException(
          'no thumbnail is available for this guid and timestamp',
        );
      }
      return result;
    } catch (error) {
      if (throwOnUnavailable) {
        if (error is ThumbnailPreviewUnavailableException) rethrow;
        throw ThumbnailPreviewUnavailableException(
          'thumbnail preview failed: $error',
          error,
        );
      }
      // Intentionally swallowed; callers simply show no preview.
      return null;
    }
  }

  /// Best-effort background warm-up; never throws.
  Future<void> prefetch({
    required String guid,
    required String filePath,
    required int timestampMs,
  }) async {
    try {
      await getThumbnail(
        guid: guid,
        filePath: filePath,
        timestampMs: timestampMs,
      );
    } on Object {
      // Best effort only.
    }
  }

  /// Drops status/failed-sheet state. Pass [guid] to scope it to one media;
  /// omit it to reset everything. Disk cache is untouched (see [clearCache]).
  void invalidate({String? guid}) {
    if (guid == null) {
      final guids = <String>{
        ..._tokens.keys,
        ..._readyMetadata.keys,
        ..._statusInFlight.keys,
      };
      for (final key in guids) {
        _tokens[key] = (_tokens[key] ?? 0) + 1;
      }
      _readyMetadata.clear();
      _statusInFlight.clear();
      _failedSheets.clear();
      return;
    }
    _tokens[guid] = (_tokens[guid] ?? 0) + 1;
    _readyMetadata.remove(guid);
    _statusInFlight.remove(guid);
    _failedSheets.removeWhere((key) => key.startsWith('$guid#'));
  }

  /// Deletes cached sheets for [guid] (or every guid), and the matching decoded
  /// images. Failures are ignored.
  Future<void> clearCache({String? guid}) async {
    if (guid == null) {
      _failedSheets.clear();
      _disposeAllDecoded();
      final directory = await _cacheDir();
      if (directory == null) return;
      try {
        await directory.delete(recursive: true);
      } on Object {
        // Best effort.
      }
      _cacheDirectoryFuture = null;
      return;
    }

    final prefix = '${_guidHash(guid)}_';
    _failedSheets.removeWhere((key) => key.startsWith('$guid#'));
    final keys = _decodedSheets.keys
        .where((key) => key.startsWith('$guid#'))
        .toList(growable: false);
    for (final key in keys) {
      final image = _decodedSheets.remove(key);
      if (image != null) _retireDecoded(key, image);
    }
    final directory = await _cacheDir();
    if (directory == null) return;
    try {
      if (!await directory.exists()) return;
      await for (final entity in directory.list()) {
        if (entity is File && p.basename(entity.path).startsWith(prefix)) {
          await entity.delete();
        }
      }
    } on Object {
      // Best effort.
    }
  }

  /// Releases decoded sheets. Subsequent calls recreate them as needed.
  void dispose() {
    _disposeAllDecoded();
  }

  Future<Uint8List?> _getThumbnail(
    String guid,
    String filePath,
    int timestampMs,
  ) async {
    if (guid.isEmpty) return null;
    final token = _tokens[guid] ?? 0;
    final metadata = await _ensureReady(guid, filePath);
    if (metadata == null || !ThumbnailLayout.isReady(metadata)) return null;
    if ((_tokens[guid] ?? 0) != token) return null;

    final frame = ThumbnailLayout.frameAt(metadata, timestampMs);
    if (frame == null) return null;

    final generation = metadata.generation!;
    final sheet = frame.sheetIndex;
    final checkKey = '$guid#$generation#$sheet';
    if (_failedSheets.contains(checkKey)) return null;

    final image = await _loadSheet(guid, generation, sheet);
    if (image == null) return null;
    if ((_tokens[guid] ?? 0) != token) return null;

    final cropKey = '$guid#$generation#${frame.frameIndex}';
    final bytes = await _cropShared(cropKey, checkKey, image, frame);
    if (bytes == null) {
      _failedSheets.add(checkKey);
      return null;
    }
    if ((_tokens[guid] ?? 0) != token) return null;
    _prefetchAdjacent(guid, metadata, sheet);
    return bytes;
  }

  Future<ThumbnailStatus?> _ensureReady(String guid, String filePath) {
    final cached = _readyMetadata[guid];
    if (cached != null && ThumbnailLayout.isReady(cached)) {
      return Future.value(cached);
    }
    final pending = _statusInFlight[guid];
    if (pending != null) return pending;
    final future = _resolveReady(guid, filePath).whenComplete(() {
      _statusInFlight.remove(guid);
    });
    _statusInFlight[guid] = future;
    return future;
  }

  Future<ThumbnailStatus?> _resolveReady(
    String guid,
    String filePath,
  ) async {
    final token = _tokens[guid] ?? 0;

    ThumbnailStatus status;
    try {
      status = await _source.thumbnailStatus(guid: guid, filePath: filePath);
    } on Object {
      return null;
    }
    if ((_tokens[guid] ?? 0) != token) return null;

    if (ThumbnailLayout.isReady(status)) {
      _readyMetadata[guid] = status;
      return status;
    }

    if (status.status == 'PENDING' || status.status == 'IN_PROGRESS') {
      return _pollUntilReady(guid, filePath, token, status);
    }

    // NONE, FAILED, stale or incomplete layout: ask the server once. force is
    // false so the server's unchanged-file guard stays in charge.
    try {
      status = await _source.generateThumbnails(
        ThumbnailGenerateRequest(guid: guid, filePath: filePath),
      );
    } on Object {
      return null;
    }
    if ((_tokens[guid] ?? 0) != token) return null;
    if (ThumbnailLayout.isReady(status)) {
      _readyMetadata[guid] = status;
      return status;
    }
    if (status.status == 'FAILED') return null;
    return _pollUntilReady(guid, filePath, token, status);
  }

  Future<ThumbnailStatus?> _pollUntilReady(
    String guid,
    String filePath,
    int token,
    ThumbnailStatus initial,
  ) async {
    final deadline = DateTime.now().add(_config.generationTimeout);
    var status = initial;
    while (DateTime.now().isBefore(deadline)) {
      if ((_tokens[guid] ?? 0) != token) return null;
      if (ThumbnailLayout.isReady(status)) {
        _readyMetadata[guid] = status;
        return status;
      }
      if (status.status == 'FAILED') return null;
      await Future<void>.delayed(_config.pollInterval);
      if ((_tokens[guid] ?? 0) != token) return null;
      try {
        status = await _source.thumbnailStatus(
          guid: guid,
          filePath: filePath,
        );
      } on Object {
        return null;
      }
    }
    return null;
  }

  Future<ui.Image?> _loadSheet(String guid, int generation, int sheet) {
    final key = '$guid#$generation#$sheet';
    final cached = _decodedSheets.remove(key);
    if (cached != null) {
      _decodedSheets[key] = cached;
      return Future.value(cached);
    }
    final pending = _sheetInFlight[key];
    if (pending != null) return pending;

    final future = _resolveSheet(guid, generation, sheet, key).whenComplete(() {
      _sheetInFlight.remove(key);
    });
    _sheetInFlight[key] = future;
    return future;
  }

  Future<ui.Image?> _resolveSheet(
    String guid,
    int generation,
    int sheet,
    String key,
  ) async {
    var bytes = await _readDisk(guid, generation, sheet);
    if (bytes == null) {
      try {
        final fetched = await _source.thumbnailSprite(
          guid: guid,
          index: sheet,
          generation: generation,
        );
        if (fetched.isEmpty) {
          _failedSheets.add(key);
          return null;
        }
        bytes = fetched;
        await _writeDisk(guid, generation, sheet, fetched);
      } on Object {
        _failedSheets.add(key);
        return null;
      }
    }

    final image = await _decode(bytes);
    if (image == null) {
      _failedSheets.add(key);
      return null;
    }
    _putDecoded(key, image);
    return image;
  }

  void _putDecoded(String key, ui.Image image) {
    final replaced = _decodedSheets.remove(key);
    if (replaced != null && !identical(replaced, image)) {
      _retireDecoded(key, replaced);
    }
    _decodedSheets[key] = image;
    while (_decodedSheets.length > _config.maxMemorySheets) {
      final oldestKey = _decodedSheets.keys.first;
      final evicted = _decodedSheets.remove(oldestKey);
      if (evicted != null) _retireDecoded(oldestKey, evicted);
    }
  }

  /// An image may still be the source of an in-progress crop; disposing it now
  /// would make that crop fail, so defer until the crop releases the key.
  void _retireDecoded(String key, ui.Image image) {
    if (_sheetsInUse.contains(key)) {
      _deferredDisposals.add(image);
      return;
    }
    image.dispose();
  }

  Future<Uint8List?> _cropShared(
    String cropKey,
    String sheetKey,
    ui.Image image,
    ThumbnailFrame frame,
  ) {
    final pending = _cropInFlight[cropKey];
    if (pending != null) return pending;
    final future = _cropProtected(sheetKey, image, frame).whenComplete(() {
      _cropInFlight.remove(cropKey);
    });
    _cropInFlight[cropKey] = future;
    return future;
  }

  Future<Uint8List?> _cropProtected(
    String key,
    ui.Image image,
    ThumbnailFrame frame,
  ) async {
    _sheetsInUse.add(key);
    try {
      return await _crop(image, frame);
    } finally {
      _sheetsInUse.remove(key);
      if (_deferredDisposals.isNotEmpty) {
        for (final deferred in _deferredDisposals) {
          deferred.dispose();
        }
        _deferredDisposals.clear();
      }
    }
  }

  void _prefetchAdjacent(
    String guid,
    ThumbnailStatus metadata,
    int sheet,
  ) {
    if (!_config.prefetchAdjacentSheets) return;
    final sheets = metadata.sheetCount ?? 0;
    final generation = metadata.generation!;
    for (final adjacent in <int>[sheet - 1, sheet + 1]) {
      if (adjacent < 0 || adjacent >= sheets) continue;
      final key = '$guid#$generation#$adjacent';
      if (_failedSheets.contains(key)) continue;
      if (_decodedSheets.containsKey(key)) continue;
      if (_sheetInFlight.containsKey(key)) continue;
      unawaited(_loadSheet(guid, generation, adjacent));
    }
  }

  Future<ui.Image?> _decode(Uint8List bytes) async {
    // instantiateImageCodec is the Future-based dart:ui decoder: malformed
    // data surfaces as an error here instead of an uncatchable zone error.
    ui.Codec? codec;
    try {
      codec =
          await ui.instantiateImageCodec(bytes).timeout(_config.decodeTimeout);
      final frame = await codec.getNextFrame().timeout(_config.decodeTimeout);
      return frame.image;
    } on Object {
      return null;
    } finally {
      codec?.dispose();
    }
  }

  Future<Uint8List?> _crop(ui.Image sheet, ThumbnailFrame frame) async {
    final width = frame.width;
    final height = frame.height;
    if (width <= 0 || height <= 0) return null;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImageRect(
      sheet,
      frame.srcRect,
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    ui.Image? cropped;
    try {
      cropped = await picture.toImage(width, height);
      final data = await cropped.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } on Object {
      return null;
    } finally {
      cropped?.dispose();
      picture.dispose();
    }
  }

  String _fileName(String guid, int generation, int index) {
    return '${_guidHash(guid)}_g${generation}_$index.jpg';
  }

  static String _guidHash(String guid) =>
      sha256.convert(utf8.encode(guid)).toString();

  Future<Uint8List?> _readDisk(String guid, int generation, int index) async {
    try {
      final directory = await _cacheDir();
      if (directory == null) return null;
      final file = File(p.join(
        directory.path,
        _fileName(guid, generation, index),
      ));
      if (!await file.exists()) return null;
      return await file.readAsBytes();
    } on Object {
      return null;
    }
  }

  Future<void> _writeDisk(
    String guid,
    int generation,
    int index,
    Uint8List bytes,
  ) async {
    try {
      final directory = await _cacheDir();
      if (directory == null) return;
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }
      final file = File(p.join(
        directory.path,
        _fileName(guid, generation, index),
      ));
      await file.writeAsBytes(bytes, flush: true);
      await _evictIfNeeded(directory);
    } on Object {
      // Cache writes are best effort.
    }
  }

  Future<void> _evictIfNeeded(Directory directory) async {
    try {
      final sizes = <File, int>{};
      var total = 0;
      await for (final entity in directory.list()) {
        if (entity is! File) continue;
        final size = await entity.length();
        sizes[entity] = size;
        total += size;
      }
      if (total <= _config.maxDiskBytes) return;
      final files = sizes.keys.toList()
        ..sort((a, b) => _mtime(a).compareTo(_mtime(b)));
      for (final file in files) {
        if (total <= _config.maxDiskBytes) break;
        total -= sizes[file] ?? 0;
        await file.delete();
      }
    } on Object {
      // Best effort.
    }
  }

  static int _mtime(File file) {
    try {
      return file.lastModifiedSync().millisecondsSinceEpoch;
    } on Object {
      return 0;
    }
  }

  void _disposeAllDecoded() {
    for (final entry in _decodedSheets.entries.toList(growable: false)) {
      _retireDecoded(entry.key, entry.value);
    }
    _decodedSheets.clear();
  }
}
