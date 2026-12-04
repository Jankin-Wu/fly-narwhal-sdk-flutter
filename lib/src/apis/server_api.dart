import '../endpoints.dart';
import '../errors.dart';
import '../models/client.dart';
import '../models/json_utils.dart';
import '../transport.dart';

/// One progress event of the server self-update SSE stream.
class ServerUpdateEvent {
  const ServerUpdateEvent({required this.event, required this.data});

  /// `update_status` while working, `update_start` as the final event.
  final String event;
  final String data;

  bool get isStarted => event == 'update_start';
}

/// FlyNarwhal `/api/**` surface: version, authorization code, generic access.
class ServerApi {
  ServerApi(this._transport);

  final Transport _transport;

  String get instanceId => _transport.instanceId;

  Future<String> getVersion() async {
    final data = await _transport.get(ServerEndpoints.version);
    return data?.toString() ?? '';
  }

  /// Activates the configured FNK2 code and binds this instance on first use.
  Future<ClientCodeInfo> activate({
    String instanceLabel = '',
    String? clientVersion,
  }) async {
    final data = await _transport.post(
      ServerEndpoints.clientActivate,
      body: {
        'instanceId': _transport.instanceId,
        'instanceLabel': instanceLabel,
        'clientVersion': clientVersion ?? '',
      },
    );
    return ClientCodeInfo.fromJson(readMap(data) ?? const {});
  }

  Future<ClientCodeInfo> me() async {
    final data = await _transport.get(ServerEndpoints.clientMe);
    return ClientCodeInfo.fromJson(readMap(data) ?? const {});
  }

  /// Starts a server update and yields its progress events.
  ///
  /// The server deliberately restarts at the end; the stream completes after
  /// the final `update_start` event. An SSE `error` event is thrown as a
  /// [FlyNarwhalException].
  Stream<ServerUpdateEvent> startUpdate({
    required String downloadUrl,
    String? hash,
    String? proxyUrl,
  }) async* {
    final body = <String, dynamic>{
      'downloadUrl': downloadUrl,
      if (hash != null && hash.isNotEmpty) 'hash': hash,
      if (proxyUrl != null && proxyUrl.isNotEmpty) 'proxyUrl': proxyUrl,
    };
    final events = _transport.openSse(
      ServerEndpoints.updateStart,
      method: 'POST',
      body: body,
    );
    await for (final event in events) {
      if (event.event == 'error') {
        throw FlyNarwhalException(
          event.data,
          path: ServerEndpoints.updateStart,
        );
      }
      if (event.event == 'update_status' || event.event == 'update_start') {
        yield ServerUpdateEvent(event: event.event!, data: event.data);
      }
    }
  }

  /// Escape hatch for endpoints not wrapped by this SDK.
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? query,
    Object? body,
  }) {
    return _transport.request(path, method: method, query: query, body: body);
  }

  Future<List<int>> requestBytes(String path, {Map<String, dynamic>? query}) {
    return _transport.getBytes(path, query: query);
  }
}
