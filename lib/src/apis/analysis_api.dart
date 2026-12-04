import '../endpoints.dart';
import '../models/analysis.dart';
import '../models/json_utils.dart';
import '../transport.dart';

/// `/api/analysis/**` wrappers.
class AnalysisApi {
  AnalysisApi(this._transport);

  final Transport _transport;

  Future<String> analyze(AnalyzeRequest request) async {
    final data = await _transport.post(
      ServerEndpoints.analyze,
      body: request.toJson(),
    );
    return data?.toString() ?? '';
  }

  Future<void> updateSeasonStatus(UpdateSeasonStatusRequest request) async {
    await _transport.post(
      ServerEndpoints.seasonStatus,
      body: request.toJson(),
    );
  }

  Future<AnalysisStatus> status({
    String type = 'SEASON',
    required String guid,
  }) async {
    final data = await _transport.get(
      ServerEndpoints.analysisStatus,
      query: {'type': type, 'guid': guid},
    );
    return AnalysisStatus.fromString(data?.toString());
  }

  Future<EpisodeSegments> segments(String episodeGuid) async {
    final data = await _transport.get(
      ServerEndpoints.segments,
      query: {'episodeGuid': episodeGuid},
    );
    return EpisodeSegments.fromJson(readMap(data) ?? const {});
  }

  Future<SmartSkipConfig> getSmartSkipConfig({String? userGuid}) async {
    final data = await _transport.get(
      ServerEndpoints.smartSkipConfig,
      query: {
        if (userGuid != null && userGuid.isNotEmpty) 'user_guid': userGuid
      },
    );
    return SmartSkipConfig.fromJson(readMap(data) ?? const {});
  }

  /// Saves the config; [config] is sent in camelCase form under `config`.
  Future<void> saveSmartSkipConfig({
    required String userGuid,
    required SmartSkipConfig config,
  }) async {
    await _transport.post(
      ServerEndpoints.smartSkipConfig,
      body: {
        'user_guid': userGuid,
        'config': config.toJson(),
      },
    );
  }

  Future<HardwareAccelerationInfo> hardwareAcceleration() async {
    final data = await _transport.get(ServerEndpoints.hardwareAcceleration);
    return HardwareAccelerationInfo.fromJson(readMap(data) ?? const {});
  }
}
