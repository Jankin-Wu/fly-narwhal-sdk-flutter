import 'json_utils.dart';

/// Request body for `POST /api/analysis/thumbnails/generate`.
class ThumbnailGenerateRequest {
  const ThumbnailGenerateRequest({
    required this.guid,
    required this.filePath,
    this.force = false,
  });

  final String guid;
  final String filePath;
  final bool force;

  Map<String, dynamic> toJson() => {
        'guid': guid,
        'file_path': filePath,
        'force': force,
      };
}

/// Sprite task state returned by the generate and status endpoints.
class ThumbnailStatus {
  const ThumbnailStatus({
    required this.guid,
    required this.status,
    required this.stale,
    this.intervalMs,
    this.thumbWidth,
    this.thumbHeight,
    this.tileCols,
    this.tileRows,
    this.sheetCount,
    this.durationMs,
    this.generation,
    this.error,
    this.errorCode,
    required this.raw,
  });

  /// `NONE` when the guid has no task row.
  final String guid;
  final String status;
  final bool stale;
  final int? intervalMs;
  final int? thumbWidth;
  final int? thumbHeight;
  final int? tileCols;
  final int? tileRows;
  final int? sheetCount;
  final int? durationMs;
  final int? generation;
  final String? error;
  final String? errorCode;
  final Map<String, dynamic> raw;

  bool get isCompleted => status == 'COMPLETED';
  bool get isNone => status == 'NONE';

  factory ThumbnailStatus.fromJson(Map<String, dynamic> json) {
    return ThumbnailStatus(
      guid: readString(json['guid']),
      status: readString(json['status'], 'NONE'),
      stale: readBool(json['stale']),
      intervalMs: readNullableInt(json['intervalMs']),
      thumbWidth: readNullableInt(json['thumbWidth']),
      thumbHeight: readNullableInt(json['thumbHeight']),
      tileCols: readNullableInt(json['tileCols']),
      tileRows: readNullableInt(json['tileRows']),
      sheetCount: readNullableInt(json['sheetCount']),
      durationMs: readNullableInt(json['durationMs']),
      generation: readNullableInt(json['generation']),
      error: readNullableString(json['error']),
      errorCode: readNullableString(json['errorCode']),
      raw: json,
    );
  }
}

/// Request body for `POST /api/analysis/thumbnails/scan/config`.
class ThumbnailScanConfigRequest {
  const ThumbnailScanConfigRequest({
    required this.enabled,
    required this.cron,
    required this.dirs,
  });

  final bool enabled;
  final String cron;
  final List<String> dirs;

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'cron': cron,
        'dirs': dirs,
      };
}

/// Scheduled scan configuration plus the live/last run snapshot.
class ThumbnailScanConfig {
  const ThumbnailScanConfig({
    required this.enabled,
    required this.cron,
    required this.dirs,
    required this.cronValid,
    this.cronError,
    this.nextRunTimeMs,
    this.scanState,
    this.currentDir,
    this.scannedFiles,
    this.lastRunTimeMs,
    this.lastFinishTimeMs,
    this.lastRunId,
    this.lastRunSource,
    this.lastStatus,
    this.lastPhase,
    this.lastSourcedCount,
    this.lastQueuedCount,
    this.lastGeneratedCount,
    this.lastFailedCount,
    this.lastGeneratingCount,
    this.lastWaitingCount,
    this.lastError,
    this.lastInaccessibleDirs = const [],
    required this.raw,
  });

  final bool enabled;
  final String cron;
  final List<String> dirs;
  final bool cronValid;
  final String? cronError;
  final int? nextRunTimeMs;

  /// IDLE / QUEUED / RUNNING.
  final String? scanState;
  final String? currentDir;
  final int? scannedFiles;

  final int? lastRunTimeMs;
  final int? lastFinishTimeMs;
  final int? lastRunId;
  final String? lastRunSource;

  /// NEVER / QUEUED / RUNNING / SUCCESS / FAILED.
  final String? lastStatus;

  /// QUEUED / SCANNING / GENERATING / SUCCESS / FAILED.
  final String? lastPhase;
  final int? lastSourcedCount;
  final int? lastQueuedCount;
  final int? lastGeneratedCount;
  final int? lastFailedCount;
  final int? lastGeneratingCount;
  final int? lastWaitingCount;
  final String? lastError;
  final List<String> lastInaccessibleDirs;
  final Map<String, dynamic> raw;

  bool get isRunning => scanState == 'RUNNING' || scanState == 'QUEUED';

  factory ThumbnailScanConfig.fromJson(Map<String, dynamic> json) {
    return ThumbnailScanConfig(
      enabled: readBool(json['enabled']),
      cron: readString(json['cron']),
      dirs: readStringList(json['dirs']),
      cronValid: readBool(json['cronValid']),
      cronError: readNullableString(json['cronError']),
      nextRunTimeMs: readNullableInt(json['nextRunTimeMs']),
      scanState: readNullableString(json['scanState']),
      currentDir: readNullableString(json['currentDir']),
      scannedFiles: readNullableInt(json['scannedFiles']),
      lastRunTimeMs: readNullableInt(json['lastRunTimeMs']),
      lastFinishTimeMs: readNullableInt(json['lastFinishTimeMs']),
      lastRunId: readNullableInt(json['lastRunId']),
      lastRunSource: readNullableString(json['lastRunSource']),
      lastStatus: readNullableString(json['lastStatus']),
      lastPhase: readNullableString(json['lastPhase']),
      lastSourcedCount: readNullableInt(json['lastSourcedCount']),
      lastQueuedCount: readNullableInt(json['lastQueuedCount']),
      lastGeneratedCount: readNullableInt(json['lastGeneratedCount']),
      lastFailedCount: readNullableInt(json['lastFailedCount']),
      lastGeneratingCount: readNullableInt(json['lastGeneratingCount']),
      lastWaitingCount: readNullableInt(json['lastWaitingCount']),
      lastError: readNullableString(json['lastError']),
      lastInaccessibleDirs: readStringList(json['lastInaccessibleDirs']),
      raw: json,
    );
  }
}

/// One failure of a scan run.
class ThumbnailScanFailure {
  const ThumbnailScanFailure({
    required this.filePath,
    required this.error,
    required this.kind,
    required this.raw,
  });

  /// Normalized media path for [kind] `FILE`, the directory path for
  /// [kind] `DIRECTORY`.
  final String filePath;
  final String error;

  /// FILE / DIRECTORY.
  final String kind;
  final Map<String, dynamic> raw;

  factory ThumbnailScanFailure.fromJson(Map<String, dynamic> json) {
    return ThumbnailScanFailure(
      filePath: readString(json['filePath']),
      error: readString(json['error']),
      kind: readString(json['kind'], 'FILE'),
      raw: json,
    );
  }
}

/// Request body for `POST /api/analysis/thumbnails/scan/cron/preview`.
class ThumbnailCronPreviewRequest {
  const ThumbnailCronPreviewRequest({required this.cron, this.count});

  final String cron;
  final int? count;

  Map<String, dynamic> toJson() => {
        'cron': cron,
        if (count != null) 'count': count,
      };
}

/// Result of validating a cron expression.
class CronPreview {
  const CronPreview({
    required this.valid,
    this.error,
    this.nextRuns = const [],
    required this.raw,
  });

  final bool valid;
  final String? error;

  /// Upcoming fire times as epoch millis, ascending.
  final List<int> nextRuns;
  final Map<String, dynamic> raw;

  factory CronPreview.fromJson(Map<String, dynamic> json) {
    return CronPreview(
      valid: readBool(json['valid']),
      error: readNullableString(json['error']),
      nextRuns: readIntList(json['nextRuns']),
      raw: json,
    );
  }
}
