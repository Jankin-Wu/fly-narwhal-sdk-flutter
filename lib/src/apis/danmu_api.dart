import 'dart:convert';

import '../endpoints.dart';
import '../errors.dart';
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
