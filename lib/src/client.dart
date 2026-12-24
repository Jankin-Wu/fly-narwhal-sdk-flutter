import 'package:http/http.dart' as http;

import 'apis/analysis_api.dart';
import 'apis/danmu_api.dart';
import 'apis/server_api.dart';
import 'client_code.dart';
import 'config.dart';
import 'instance_id.dart';
import 'thumbnail_preview.dart';
import 'transport.dart';
import 'whitebox_worker.dart';

/// Entry point for the FlyNarwhal SDK.
///
/// Use [create] so the white-box library (release mode) is resolved before the
/// first request. In dev mode no library is loaded and no `Fnwb` header is sent.
class FlyNarwhalClient {
  FlyNarwhalClient._({
    required this.config,
    required this.mode,
    required this.instanceId,
    required Transport transport,
  }) : _transport = transport,
       server = ServerApi(transport),
       analysis = AnalysisApi(transport),
       danmu = DanmuApi(transport);

  final SdkConfig config;
  final SdkMode mode;
  final String instanceId;

  final Transport _transport;
  final ServerApi server;
  final AnalysisApi analysis;
  final DanmuApi danmu;

  ThumbnailPreviewService? _thumbnailPreview;

  /// Ready-to-use timestamp thumbnails. Created on first access.
  ThumbnailPreviewService get thumbnailPreview =>
      _thumbnailPreview ??= ThumbnailPreviewService(analysis);

  static Future<FlyNarwhalClient> create(SdkConfig config) async {
    final mode = config.effectiveMode;
    final code = Fnk2Code.tryParse(config.authCode);
    final signKey = code == null ? null : await code.deriveSignKey();
    final instanceId = config.instanceId?.trim().isNotEmpty == true
        ? config.instanceId!.trim()
        : await _generateInstanceId(config.instanceIdClient);

    final signer = config.whiteboxSigner;
    final worker = signer == null && mode == SdkMode.release
        ? await WhiteboxSigningWorker.startDefault(config.whiteboxPath)
        : null;

    try {
      final transport = Transport(
        config: config,
        mode: mode,
        instanceId: instanceId,
        code: code,
        signKey: signKey,
        signer: signer,
        signingWorker: worker,
        client: config.httpClient ?? http.Client(),
      );
      return FlyNarwhalClient._(
        config: config,
        mode: mode,
        instanceId: instanceId,
        transport: transport,
      );
    } catch (_) {
      worker?.close();
      rethrow;
    }
  }

  static Future<String> _generateInstanceId(String? client) async {
    final environment = resolveInstanceIdEnvironment();
    final resolvedClient = client?.trim().isNotEmpty == true
        ? client!.trim()
        : await resolveHostProjectName();
    return generateInstanceId(
      deviceSegment: environment.deviceSegment,
      platformSegment: environment.platformSegment,
      machineSegment: environment.machineSegment,
      client: resolvedClient,
    );
  }

  void close() {
    _thumbnailPreview?.dispose();
    _thumbnailPreview = null;
    _transport.close();
  }
}
