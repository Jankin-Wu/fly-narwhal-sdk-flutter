import 'dart:convert';

import '../endpoints.dart';
import '../errors.dart';
import '../models/danmu_source.dart';
import '../models/danmaku.dart';
import '../models/json_utils.dart';
import '../transport.dart';

const String danmakuWholeWorkKey = 'default';

/// Danmaku SSE client (`/api/danmu/get`).
class DanmuApi {
  DanmuApi(this._transport);

  final Transport _transport;

  /// Connects, waits for the first `danmu` event and parses it.
  ///
  /// The server may answer with a bare list (whole work) or a map keyed by
  /// episode/part. Both shapes are normalized to a map of lists.
  Future<Map<String, List<Danmaku>>> getDanmaku(DanmakuQuery query) async {
    final events = _transport.openSse(
      ServerEndpoints.danmaku,
      query: query.toQueryParameters(),
    );
    await for (final event in events) {
      if (event.event == 'error') {
        throw FlyNarwhalException(
          'danmaku stream error: ${event.data}',
          path: ServerEndpoints.danmaku,
        );
      }
      if (event.event == 'danmu') {
        return _parsePayload(event.data);
      }
    }
    return const {};
  }

  /// Raw SSE events for callers that want to handle reconnect logic.
  Stream<SseEvent> openStream(DanmakuQuery query) {
    return _transport.openSse(
      ServerEndpoints.danmaku,
      query: query.toQueryParameters(),
    );
  }

  /// Reads the runtime-editable danmu source configuration.
  Future<DanmuSourceConfig> getSourceConfig() async {
    final data = await _transport.get(ServerEndpoints.danmuSourceConfig);
    return DanmuSourceConfig.fromJson(readMap(data) ?? const {});
  }

  /// Upserts the single dandanplay relay.
  Future<void> saveDandanRelay(DanmuDandanConfig config) async {
    await _transport.post(
      ServerEndpoints.danmuSourceConfigDandan,
      body: config.toJson(),
    );
  }

  /// Inserts (no id) or updates (with id) one fallback server.
  Future<void> saveFallbackServer(DanmuFallbackServer server) async {
    await _transport.post(
      ServerEndpoints.danmuSourceConfigFallback,
      body: server.toJson(),
    );
  }

  Future<void> deleteFallbackServer(int id) async {
    await _transport.request(
      '${ServerEndpoints.danmuSourceConfigFallback}/$id',
      method: 'DELETE',
    );
  }

  /// Upserts the dandanplay open-network credentials and their enable switch.
  Future<void> saveDandanAccount(DanmuAccount account) async {
    await _transport.post(
      ServerEndpoints.danmuSourceConfigDandanAccount,
      body: account.toJson(),
    );
  }

  /// Picks which dandan channel is tried first.
  Future<void> setDandanPreferred({required bool officialPreferred}) async {
    await _transport.post(
      ServerEndpoints.danmuSourceConfigDandanPreferred,
      body: {'official_preferred': officialPreferred},
    );
  }

  /// Probes the official open API with [account]'s credentials (or the stored
  /// ones when a field is blank). The signature is computed server-side.
  Future<DanmuProbeResult> testDandanAccount(DanmuAccount account) async {
    final data = await _transport.post(
      ServerEndpoints.danmuSourceConfigDandanAccountTest,
      body: account.toJson(),
    );
    return DanmuProbeResult.fromJson(readMap(data) ?? const {});
  }

  Map<String, List<Danmaku>> _parsePayload(String data) {
    final decoded = jsonDecode(data);
    if (decoded is List) {
      return {danmakuWholeWorkKey: _parseList(decoded)};
    }
    if (decoded is Map) {
      return decoded.map(
        (key, value) => MapEntry(
          key.toString(),
          _parseList(value is List ? value : const []),
        ),
      );
    }
    return const {};
  }

  List<Danmaku> _parseList(List<dynamic> raw) {
    return raw
        .whereType<Map>()
        .map((item) => Danmaku.fromJson(readMap(item) ?? const {}))
        .toList(growable: false);
  }
}
