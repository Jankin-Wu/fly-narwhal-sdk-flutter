import 'dart:convert';

import '../endpoints.dart';
import '../models/client.dart';
import '../models/json_utils.dart';
import '../models/media.dart';
import '../transport.dart';

/// fnOS media API wrappers (`/v/api/v1/**`).
class MediaApi {
  MediaApi(this._transport);

  final Transport _transport;

  String get token => _transport.token;

  /// Logs in with the NAS account and stores the returned session token.
  Future<LoginResponse> login({
    required String username,
    required String password,
    String appName = 'trimemedia-web',
  }) async {
    final data = await _transport.post(
      MediaEndpoints.login,
      body: {
        'username': username,
        'password': password,
        'app_name': appName,
      },
    );
    final response = LoginResponse.fromJson(readMap(data) ?? const {});
    _transport.token = response.token;
    _transport.cookie = _mergeCookie(
      _transport.cookie,
      'Trim-MC-token=${response.token}',
    );
    return response;
  }

  Future<void> logout() async {
    await _transport.post(MediaEndpoints.logout);
    _transport.token = '';
    _transport.cookie = _removeCookie(_transport.cookie, 'Trim-MC-token');
  }

  Future<UserInfo> userInfo() async {
    final data = await _transport.get(MediaEndpoints.userInfo);
    return UserInfo.fromJson(readMap(data) ?? const {});
  }

  Future<List<MediaDb>> mediaDbList() async {
    final data = await _transport.get(MediaEndpoints.mediaDbList);
    return _asMapList(data).map(MediaDb.fromJson).toList(growable: false);
  }

  Future<Map<String, int>> mediaDbSum() async {
    final data = await _transport.get(MediaEndpoints.mediaDbSum);
    final map = readMap(data);
    if (map == null) return const {};
    return map.map(
      (key, value) => MapEntry(key, readInt(value)),
    );
  }

  Future<List<PlayDetail>> playList() async {
    final data = await _transport.get(MediaEndpoints.playList);
    return _asMapList(data).map(PlayDetail.fromJson).toList(growable: false);
  }

  Future<ItemListPage> itemList(ItemListQuery query) async {
    final data = await _transport.post(
      MediaEndpoints.itemList,
      body: query.toJson(),
    );
    return ItemListPage.fromJson(readMap(data) ?? const {});
  }

  Future<ItemListPage> favoriteList(ItemListQuery query) async {
    final data = await _transport.post(
      MediaEndpoints.favoriteList,
      body: query.toJson(),
    );
    return ItemListPage.fromJson(readMap(data) ?? const {});
  }

  Future<ItemDetail> itemDetail(String guid) async {
    final data = await _transport.get(MediaEndpoints.itemDetail(guid));
    return ItemDetail.fromJson(readMap(data) ?? const {});
  }

  Future<List<MediaItem>> search(String query) async {
    final data = await _transport.get(
      MediaEndpoints.searchList,
      query: {'q': query},
    );
    return _asMapList(data).map(MediaItem.fromJson).toList(growable: false);
  }

  Future<PlayInfo?> playInfo({
    required String itemGuid,
    String? mediaGuid,
  }) async {
    final data = await _transport.post(
      MediaEndpoints.playInfo,
      body: {
        'item_guid': itemGuid,
        if (mediaGuid != null && mediaGuid.isNotEmpty) 'media_guid': mediaGuid,
      },
    );
    final map = readMap(data);
    return map == null ? null : PlayInfo.fromJson(map);
  }

  Future<StreamList?> streamList(String guid) async {
    final data = await _transport.get(MediaEndpoints.streamList(guid));
    final map = readMap(data);
    return map == null ? null : StreamList.fromJson(map);
  }

  Future<StreamInfo> streamInfo(StreamRequest request) async {
    final data = await _transport.post(
      MediaEndpoints.stream,
      body: request.toJson(),
    );
    return StreamInfo.fromJson(readMap(data) ?? const {});
  }

  /// Resolves a playable link. Remember to pass a concrete [videoEncoder]
  /// (`h264`/`hevc`); echoing the source codec causes server error 8192.
  Future<PlayVideoResponse> playVideo(PlayPlayRequest request) async {
    final data = await _transport.post(
      MediaEndpoints.playPlay,
      body: request.toJson(),
    );
    return PlayVideoResponse.fromJson(readMap(data) ?? const {});
  }

  Future<void> playRecord(PlayRecordRequest request) async {
    await _transport.post(
      MediaEndpoints.playRecord,
      body: request.toJson(),
    );
  }

  Future<void> setFavorite(String itemGuid, {required bool favorite}) async {
    final body = {'item_guid': itemGuid};
    await _transport.request(
      MediaEndpoints.favorite,
      method: favorite ? 'PUT' : 'DELETE',
      body: body,
    );
  }

  Future<void> setWatched(String itemGuid, {required bool watched}) async {
    final body = {'item_guid': itemGuid};
    await _transport.request(
      MediaEndpoints.watched,
      method: watched ? 'POST' : 'DELETE',
      body: body,
    );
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

  List<Map<String, dynamic>> _asMapList(dynamic data) {
    if (data is List) return readMapList(data);
    final map = readMap(data);
    if (map != null && map['list'] is List) return readMapList(map['list']);
    return const [];
  }

  static String _mergeCookie(String existing, String addition) {
    final parts = <String>[];
    final seen = <String>{};
    for (final raw in '$existing; $addition'.split(';')) {
      final part = raw.trim();
      if (part.isEmpty) continue;
      final separator = part.indexOf('=');
      if (separator <= 0) continue;
      final name = part.substring(0, separator).trim().toLowerCase();
      if (seen.add(name)) parts.add(part);
    }
    return parts.join('; ');
  }

  static String _removeCookie(String existing, String name) {
    final target = name.toLowerCase();
    return existing.split(';').map((part) => part.trim()).where((part) {
      final separator = part.indexOf('=');
      if (separator <= 0) return false;
      return part.substring(0, separator).trim().toLowerCase() != target;
    }).join('; ');
  }
}

/// Exposed for callers that need to encode a JSON body exactly once.
String encodeJsonBody(Object value) => jsonEncode(value);
