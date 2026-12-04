import '../endpoints.dart';
import '../models/client.dart';
import '../models/json_utils.dart';
import '../transport.dart';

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
