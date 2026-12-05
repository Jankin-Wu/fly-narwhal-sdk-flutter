import 'json_utils.dart';

enum AnalysisStatus {
  preparing,
  pending,
  inProgress,
  partialSuccess,
  completed,
  failed;

  static AnalysisStatus fromString(String? value) {
    return switch (value) {
      'PREPARING' => AnalysisStatus.preparing,
      'PENDING' => AnalysisStatus.pending,
      'IN_PROGRESS' => AnalysisStatus.inProgress,
      'PARTIAL_SUCCESS' => AnalysisStatus.partialSuccess,
      'COMPLETED' => AnalysisStatus.completed,
      'FAILED' => AnalysisStatus.failed,
      _ => throw FormatException('Unknown analysis status: $value'),
    };
  }

  String get jsonValue => switch (this) {
        AnalysisStatus.preparing => 'PREPARING',
        AnalysisStatus.pending => 'PENDING',
        AnalysisStatus.inProgress => 'IN_PROGRESS',
        AnalysisStatus.partialSuccess => 'PARTIAL_SUCCESS',
        AnalysisStatus.completed => 'COMPLETED',
        AnalysisStatus.failed => 'FAILED',
      };

  bool get isRunning =>
      this == AnalysisStatus.preparing ||
      this == AnalysisStatus.pending ||
      this == AnalysisStatus.inProgress;

  bool get isCompleted => this == AnalysisStatus.completed;
}

class EpisodeSegment {
  const EpisodeSegment({
    required this.start,
    required this.end,
    required this.valid,
  });

  final double start;
  final double end;
  final bool valid;

  factory EpisodeSegment.fromJson(Map<String, dynamic> json) {
    return EpisodeSegment(
      start: readDouble(json['start']),
      end: readDouble(json['end']),
      valid: readBool(json['valid']),
    );
  }

  Map<String, dynamic> toJson() => {
        'start': start,
        'end': end,
        'valid': valid,
      };
}

class EpisodeSegments {
  const EpisodeSegments({
    this.intro,
    this.credits,
    this.recap,
    this.preview,
    this.commercials = const [],
    required this.raw,
  });

  final EpisodeSegment? intro;
  final EpisodeSegment? credits;
  final EpisodeSegment? recap;
  final EpisodeSegment? preview;
  final List<EpisodeSegment> commercials;
  final Map<String, dynamic> raw;

  factory EpisodeSegments.fromJson(Map<String, dynamic> json) {
    final rawCommercials = json['commercials'] ?? json['commercial'];
    final commercials = <EpisodeSegment>[];
    if (rawCommercials is List) {
      commercials.addAll(rawCommercials.whereType<Map>().map(
            (item) => EpisodeSegment.fromJson(Map<String, dynamic>.from(item)),
          ));
    } else if (rawCommercials is Map) {
      commercials.add(
        EpisodeSegment.fromJson(Map<String, dynamic>.from(rawCommercials)),
      );
    }
    return EpisodeSegments(
      intro: _segment(json['intro']),
      credits: _segment(json['credits']),
      recap: _segment(json['recap']),
      preview: _segment(json['preview']),
      commercials: commercials,
      raw: json,
    );
  }

  static EpisodeSegment? _segment(Object? value) {
    final map = readMap(value);
    return map == null ? null : EpisodeSegment.fromJson(map);
  }
}

class HardwareAccelerationDevice {
  const HardwareAccelerationDevice({
    required this.id,
    required this.name,
    required this.vendor,
    required this.discrete,
    required this.available,
    required this.methods,
    required this.preferredMethod,
    required this.reason,
    required this.raw,
  });

  final String id;
  final String name;
  final String vendor;
  final bool discrete;
  final bool available;
  final List<String> methods;
  final String preferredMethod;
  final String reason;
  final Map<String, dynamic> raw;

  factory HardwareAccelerationDevice.fromJson(Map<String, dynamic> json) {
    return HardwareAccelerationDevice(
      id: readString(json['id']),
      name: readString(json['name']),
      vendor: readString(json['vendor']),
      discrete: readBool(json['discrete']),
      available: readBool(json['available']),
      methods: readStringList(json['methods']),
      preferredMethod: readString(json['preferredMethod']),
      reason: readString(json['reason']),
      raw: json,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'vendor': vendor,
        'discrete': discrete,
        'available': available,
        'methods': methods,
        'preferredMethod': preferredMethod,
        'reason': reason,
      };
}

class HardwareAccelerationInfo {
  const HardwareAccelerationInfo({
    required this.resolvedGpu,
    required this.devices,
    required this.raw,
  });

  final String resolvedGpu;
  final List<HardwareAccelerationDevice> devices;
  final Map<String, dynamic> raw;

  List<HardwareAccelerationDevice> get selectable =>
      devices.where((device) => device.available).toList(growable: false);

  factory HardwareAccelerationInfo.fromJson(Map<String, dynamic> json) {
    return HardwareAccelerationInfo(
      resolvedGpu: readString(json['resolvedGpu'], 'none'),
      devices: readMapList(json['devices'])
          .map(HardwareAccelerationDevice.fromJson)
          .toList(growable: false),
      raw: json,
    );
  }

  Map<String, dynamic> toJson() => {
        'resolvedGpu': resolvedGpu,
        'devices': devices.map((device) => device.toJson()).toList(),
      };
}

/// Server-wide GPU hardware-decode setting, returned by
/// GET/POST /api/analysis/gpu-config. One setting governs every server ffmpeg
/// use: smart skip analysis scans and video thumbnail generation.
class GpuDecodeConfig {
  const GpuDecodeConfig({
    required this.hwAccel,
    required this.hwAccelEnabled,
    required this.hwAccelCpuFallback,
    required this.resolvedGpu,
    required this.raw,
  });

  /// A detected device id such as `gpu0`, or `none` for software decoding.
  final String hwAccel;
  final bool hwAccelEnabled;
  final bool hwAccelCpuFallback;

  /// The GPU the stored selection resolves to (the default GPU when it is
  /// gone or unavailable), or `none`.
  final String resolvedGpu;
  final Map<String, dynamic> raw;

  factory GpuDecodeConfig.fromJson(Map<String, dynamic> json) {
    return GpuDecodeConfig(
      hwAccel: readString(json['hwAccel'], 'none'),
      hwAccelEnabled: readBool(json['hwAccelEnabled'], true),
      hwAccelCpuFallback: readBool(json['hwAccelCpuFallback'], true),
      resolvedGpu: readString(json['resolvedGpu'], 'none'),
      raw: json,
    );
  }

  Map<String, dynamic> toJson() => {
        'hwAccel': hwAccel,
        'hwAccelEnabled': hwAccelEnabled,
        'hwAccelCpuFallback': hwAccelCpuFallback,
        'resolvedGpu': resolvedGpu,
      };
}

/// Editable payload for POST /api/analysis/gpu-config. The server rejects an
/// unknown device id with a user-presentable message.
class GpuDecodeConfigRequest {
  const GpuDecodeConfigRequest({
    required this.hwAccel,
    required this.hwAccelEnabled,
    required this.hwAccelCpuFallback,
  });

  final String hwAccel;
  final bool hwAccelEnabled;
  final bool hwAccelCpuFallback;

  Map<String, dynamic> toJson() => {
        'hw_accel': hwAccel,
        'hw_accel_enabled': hwAccelEnabled,
        'hw_accel_cpu_fallback': hwAccelCpuFallback,
      };
}

class SmartSkipConfig {
  const SmartSkipConfig({
    required this.scanIntroduction,
    required this.scanCredits,
    required this.scanRecap,
    required this.scanPreview,
    required this.scanCommercial,
    required this.analysisPercent,
    required this.analysisLengthLimit,
    required this.minimumIntroDuration,
    required this.maximumIntroDuration,
    required this.minimumCreditsDuration,
    required this.maximumCreditsDuration,
    required this.maximumMovieCreditsDuration,
    required this.minimumRecapDuration,
    required this.maximumRecapDuration,
    required this.minimumPreviewDuration,
    required this.maximumPreviewDuration,
    required this.minimumCommercialDuration,
    required this.maximumCommercialDuration,
    required this.adjustIntroBasedOnChapters,
    required this.adjustIntroBasedOnSilence,
    required this.silenceDetectionMaximumNoise,
    required this.silenceDetectionMinimumDuration,
    required this.introEndOffset,
    required this.introStartOffset,
    required this.creditsEndOffset,
    required this.chapterAnalyzerIntroductionPattern,
    required this.chapterAnalyzerEndCreditsPattern,
    required this.chapterAnalyzerRecapPattern,
    required this.chapterAnalyzerPreviewPattern,
    required this.chapterAnalyzerCommercialPattern,
    required this.preferChromaprint,
    required this.maximumFingerprintPointDifferences,
    required this.maximumTimeSkip,
    required this.useAlternativeBlackFrameAnalyzer,
    required this.blackFrameMinimumPercentage,
    required this.blackFrameThreshold,
    required this.animeDetection,
    required this.raw,
  });

  final bool scanIntroduction;
  final bool scanCredits;
  final bool scanRecap;
  final bool scanPreview;
  final bool scanCommercial;
  final int analysisPercent;
  final int analysisLengthLimit;
  final int minimumIntroDuration;
  final int maximumIntroDuration;
  final int minimumCreditsDuration;
  final int maximumCreditsDuration;
  final int maximumMovieCreditsDuration;
  final int minimumRecapDuration;
  final int maximumRecapDuration;
  final int minimumPreviewDuration;
  final int maximumPreviewDuration;
  final int minimumCommercialDuration;
  final int maximumCommercialDuration;
  final bool adjustIntroBasedOnChapters;
  final bool adjustIntroBasedOnSilence;
  final int silenceDetectionMaximumNoise;
  final double silenceDetectionMinimumDuration;
  final int introEndOffset;
  final int introStartOffset;
  final int creditsEndOffset;
  final String chapterAnalyzerIntroductionPattern;
  final String chapterAnalyzerEndCreditsPattern;
  final String chapterAnalyzerRecapPattern;
  final String chapterAnalyzerPreviewPattern;
  final String chapterAnalyzerCommercialPattern;
  final bool preferChromaprint;
  final int maximumFingerprintPointDifferences;
  final double maximumTimeSkip;
  final bool useAlternativeBlackFrameAnalyzer;
  final int blackFrameMinimumPercentage;
  final int blackFrameThreshold;
  final bool animeDetection;
  final Map<String, dynamic> raw;

  factory SmartSkipConfig.fromJson(Map<String, dynamic> json) {
    return SmartSkipConfig(
      scanIntroduction: readBool(json['scanIntroduction'], true),
      scanCredits: readBool(json['scanCredits'], true),
      scanRecap: readBool(json['scanRecap'], true),
      scanPreview: readBool(json['scanPreview'], true),
      scanCommercial: readBool(json['scanCommercial']),
      analysisPercent: readInt(json['analysisPercent'], 25),
      analysisLengthLimit: readInt(json['analysisLengthLimit'], 10),
      minimumIntroDuration: readInt(json['minimumIntroDuration'], 15),
      maximumIntroDuration: readInt(json['maximumIntroDuration'], 120),
      minimumCreditsDuration: readInt(json['minimumCreditsDuration'], 15),
      maximumCreditsDuration: readInt(json['maximumCreditsDuration'], 450),
      maximumMovieCreditsDuration:
          readInt(json['maximumMovieCreditsDuration'], 900),
      minimumRecapDuration: readInt(json['minimumRecapDuration'], 15),
      maximumRecapDuration: readInt(json['maximumRecapDuration'], 120),
      minimumPreviewDuration: readInt(json['minimumPreviewDuration'], 15),
      maximumPreviewDuration: readInt(json['maximumPreviewDuration'], 120),
      minimumCommercialDuration: readInt(json['minimumCommercialDuration'], 15),
      maximumCommercialDuration:
          readInt(json['maximumCommercialDuration'], 120),
      adjustIntroBasedOnChapters:
          readBool(json['adjustIntroBasedOnChapters'], true),
      adjustIntroBasedOnSilence:
          readBool(json['adjustIntroBasedOnSilence'], true),
      silenceDetectionMaximumNoise:
          readInt(json['silenceDetectionMaximumNoise'], -50),
      silenceDetectionMinimumDuration:
          readDouble(json['silenceDetectionMinimumDuration'], 0.33),
      introEndOffset: readInt(json['introEndOffset']),
      introStartOffset: readInt(json['introStartOffset']),
      creditsEndOffset: readInt(json['creditsEndOffset']),
      chapterAnalyzerIntroductionPattern:
          readString(json['chapterAnalyzerIntroductionPattern']),
      chapterAnalyzerEndCreditsPattern:
          readString(json['chapterAnalyzerEndCreditsPattern']),
      chapterAnalyzerRecapPattern:
          readString(json['chapterAnalyzerRecapPattern']),
      chapterAnalyzerPreviewPattern:
          readString(json['chapterAnalyzerPreviewPattern']),
      chapterAnalyzerCommercialPattern:
          readString(json['chapterAnalyzerCommercialPattern']),
      preferChromaprint: readBool(json['preferChromaprint']),
      maximumFingerprintPointDifferences:
          readInt(json['maximumFingerprintPointDifferences'], 6),
      maximumTimeSkip: readDouble(json['maximumTimeSkip'], 3.5),
      useAlternativeBlackFrameAnalyzer:
          readBool(json['useAlternativeBlackFrameAnalyzer']),
      blackFrameMinimumPercentage:
          readInt(json['blackFrameMinimumPercentage'], 85),
      blackFrameThreshold: readInt(json['blackFrameThreshold'], 28),
      animeDetection: readBool(json['animeDetection']),
      raw: json,
    );
  }

  Map<String, dynamic> toJson() => {
        'scanIntroduction': scanIntroduction,
        'scanCredits': scanCredits,
        'scanRecap': scanRecap,
        'scanPreview': scanPreview,
        'scanCommercial': scanCommercial,
        'analysisPercent': analysisPercent,
        'analysisLengthLimit': analysisLengthLimit,
        'minimumIntroDuration': minimumIntroDuration,
        'maximumIntroDuration': maximumIntroDuration,
        'minimumCreditsDuration': minimumCreditsDuration,
        'maximumCreditsDuration': maximumCreditsDuration,
        'maximumMovieCreditsDuration': maximumMovieCreditsDuration,
        'minimumRecapDuration': minimumRecapDuration,
        'maximumRecapDuration': maximumRecapDuration,
        'minimumPreviewDuration': minimumPreviewDuration,
        'maximumPreviewDuration': maximumPreviewDuration,
        'minimumCommercialDuration': minimumCommercialDuration,
        'maximumCommercialDuration': maximumCommercialDuration,
        'adjustIntroBasedOnChapters': adjustIntroBasedOnChapters,
        'adjustIntroBasedOnSilence': adjustIntroBasedOnSilence,
        'silenceDetectionMaximumNoise': silenceDetectionMaximumNoise,
        'silenceDetectionMinimumDuration': silenceDetectionMinimumDuration,
        'introEndOffset': introEndOffset,
        'introStartOffset': introStartOffset,
        'creditsEndOffset': creditsEndOffset,
        'chapterAnalyzerIntroductionPattern':
            chapterAnalyzerIntroductionPattern,
        'chapterAnalyzerEndCreditsPattern': chapterAnalyzerEndCreditsPattern,
        'chapterAnalyzerRecapPattern': chapterAnalyzerRecapPattern,
        'chapterAnalyzerPreviewPattern': chapterAnalyzerPreviewPattern,
        'chapterAnalyzerCommercialPattern': chapterAnalyzerCommercialPattern,
        'preferChromaprint': preferChromaprint,
        'maximumFingerprintPointDifferences':
            maximumFingerprintPointDifferences,
        'maximumTimeSkip': maximumTimeSkip,
        'useAlternativeBlackFrameAnalyzer': useAlternativeBlackFrameAnalyzer,
        'blackFrameMinimumPercentage': blackFrameMinimumPercentage,
        'blackFrameThreshold': blackFrameThreshold,
        'animeDetection': animeDetection,
      };
}

class QueuedEpisode {
  const QueuedEpisode({
    required this.guid,
    required this.filePath,
    required this.episodeNumber,
    required this.seasonNumber,
  });

  final String guid;
  final String filePath;
  final int episodeNumber;
  final int seasonNumber;

  Map<String, dynamic> toJson() => {
        'guid': guid,
        'file_path': filePath,
        'episode_number': episodeNumber,
        'season_number': seasonNumber,
      };
}

class AnalyzeRequest {
  const AnalyzeRequest({
    required this.seasonGuid,
    required this.seasonPath,
    required this.episodes,
    required this.tvTitle,
    required this.seasonNumber,
    this.userGuid,
  });

  final String seasonGuid;
  final String seasonPath;
  final List<QueuedEpisode> episodes;
  final String tvTitle;
  final int seasonNumber;
  final String? userGuid;

  Map<String, dynamic> toJson() => {
        'season_guid': seasonGuid,
        'season_path': seasonPath,
        'episodes': episodes.map((episode) => episode.toJson()).toList(),
        'tv_title': tvTitle,
        'season_number': seasonNumber,
        if (userGuid != null && userGuid!.isNotEmpty) 'user_guid': userGuid,
      };
}

class UpdateSeasonStatusRequest {
  const UpdateSeasonStatusRequest({
    required this.seasonGuids,
    required this.status,
  });

  final List<String> seasonGuids;
  final String status;

  Map<String, dynamic> toJson() => {
        'season_guids': seasonGuids,
        'status': status,
      };
}
