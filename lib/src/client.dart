import 'package:http/http.dart' as http;

import 'apis/analysis_api.dart';
import 'apis/danmu_api.dart';
import 'apis/media_api.dart';
import 'apis/server_api.dart';
import 'client_code.dart';
import 'config.dart';
import 'instance_id.dart';
import 'transport.dart';
import 'whitebox.dart';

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
  })  : _transport = transport,
        server = ServerApi(transport),
        media = MediaApi(transport),
        analysis = AnalysisApi(transport),
        danmu = DanmuApi(transport);

  final SdkConfig config;
  final SdkMode mode;
  final String instanceId;

  final Transport _transport;
  final ServerApi server;
  final MediaApi media;
  final AnalysisApi analysis;
  final DanmuApi danmu;

  String get token => _transport.token;
  set token(String value) => _transport.token = value;

  String get cookie => _transport.cookie;
  set cookie(String value) => _transport.cookie = value;

  static Future<FlyNarwhalClient> create(SdkConfig config) async {
    final mode = config.effectiveMode;
    final code = Fnk2Code.tryParse(config.authCode);
    final signKey = code == null ? null : await code.deriveSignKey();
    final instanceId = config.instanceId?.trim().isNotEmpty == true
        ? config.instanceId!.trim()
        : generateInstanceId(
            os: resolveInstanceIdEnvironment().os,
            arch: resolveInstanceIdEnvironment().arch,
          );

    WhiteboxSignerLike? signer = config.whiteboxSigner;
    if (signer == null && mode == SdkMode.release) {
      signer = await loadWhiteboxSigner(
        mode: mode,
        path: config.whiteboxPath,
      );
    }

    final transport = Transport(
      config: config,
      mode: mode,
      instanceId: instanceId,
      code: code,
      signKey: signKey,
      signer: signer,
      token: config.token,
      cookie: config.cookie,
      client: config.httpClient ?? http.Client(),
    );
    return FlyNarwhalClient._(
      config: config,
      mode: mode,
      instanceId: instanceId,
      transport: transport,
    );
  }

  void close() => _transport.close();
}
