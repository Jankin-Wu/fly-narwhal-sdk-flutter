import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'client_code.dart';
import 'config.dart';
import 'constants.dart';
import 'crypto.dart' as sdk_crypto;
import 'errors.dart';
import 'models/envelope.dart';
import 'signing.dart';

class ApiResponse {
  const ApiResponse({
    required this.statusCode,
    required this.code,
    required this.message,
    required this.data,
    required this.headers,
  });

  final int statusCode;
  final int code;
  final String message;
  final dynamic data;
  final Map<String, String> headers;
}

class SseEvent {
  const SseEvent({required this.event, required this.data});

  final String? event;
  final String data;
}

/// HTTP transport shared by every API wrapper.
///
/// It owns signing, the response envelope and SSE framing so the API classes
/// stay thin.
class Transport {
  Transport({
    required this.config,
    required this.mode,
    required this.instanceId,
    required Fnk2Code? code,
    required List<int>? signKey,
    required WhiteboxSignerLike? signer,
    this.token = '',
    this.cookie = '',
    Uint8List? keyx,
    http.Client? client,
  })  : _code = code,
        _signKey = signKey,
        _signer = signer,
        keyx = keyx ?? sdk_crypto.randomBytes(32),
        _client = client ?? http.Client();

  final SdkConfig config;
  final SdkMode mode;
  final String instanceId;
  final Fnk2Code? _code;
  final List<int>? _signKey;
  final WhiteboxSignerLike? _signer;
  final http.Client _client;

  final Uint8List keyx;

  String token;
  String cookie;

  void close() => _client.close();

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) {
    return request(path, method: 'GET', query: query);
  }

  Future<dynamic> post(String path, {Object? body}) {
    return request(path, method: 'POST', body: body);
  }

  Future<Uint8List> getBytes(String path, {Map<String, dynamic>? query}) {
    return requestBytes(path, method: 'GET', query: query);
  }

  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? query,
    Object? body,
  }) async {
    final response = await _send(
      path,
      method: method,
      query: query,
      body: body,
    );
    return response.data;
  }

  Future<Uint8List> requestBytes(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? query,
    Object? body,
  }) async {
    final response = await _send(
      path,
      method: method,
      query: query,
      body: body,
      rawBytes: true,
    );
    final data = response.data;
    if (data is Uint8List) return data;
    if (data is List<int>) return Uint8List.fromList(data);
    throw FlyNarwhalException(
      'expected binary response',
      httpStatus: response.statusCode,
      path: path,
    );
  }

  Stream<SseEvent> openSse(
    String path, {
    Map<String, dynamic>? query,
    String method = 'GET',
    Object? body,
  }) async* {
    final request = await _buildRequest(
      path,
      method: method,
      query: query,
      body: body,
      accept: 'text/event-stream',
    );
    http.StreamedResponse response;
    try {
      response = await _client.send(request);
    } on Object catch (error) {
      throw _networkError(error, path);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final bytes = await response.stream.toBytes();
      _throwForStatus(response.statusCode, bytes, path);
    }
    yield* _parseSse(response.stream);
  }

  Future<ApiResponse> _send(
    String path, {
    required String method,
    Map<String, dynamic>? query,
    Object? body,
    bool rawBytes = false,
  }) async {
    final request = await _buildRequest(
      path,
      method: method,
      query: query,
      body: body,
      accept: rawBytes ? '*/*' : 'application/json',
    );
    http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(config.receiveTimeout);
    } on TimeoutException {
      throw ServerUnreachableException(
        'request timed out after ${config.receiveTimeout.inSeconds}s',
        path: path,
      );
    } on Object catch (error) {
      throw _networkError(error, path);
    }

    final status = response.statusCode;
    final headers = response.headers;
    _noteAuthHeaders(headers);
    final bytes = await response.stream.toBytes();
    if (status < 200 || status >= 300) {
      _throwForStatus(status, bytes, path);
    }
    if (rawBytes) {
      return ApiResponse(
        statusCode: status,
        code: 0,
        message: '',
        data: bytes,
        headers: headers,
      );
    }
    if (bytes.isEmpty) {
      return ApiResponse(
        statusCode: status,
        code: 0,
        message: '',
        data: null,
        headers: headers,
      );
    }

    final decoded = _decodeJson(bytes, path);
    if (path.startsWith(serverApiPrefix)) {
      return await _decodeServerEnvelope(decoded, status, headers, path);
    }
    if (path.startsWith(mediaApiPrefix)) {
      return _decodeMediaEnvelope(decoded, status, headers, path);
    }
    return ApiResponse(
      statusCode: status,
      code: 0,
      message: '',
      data: decoded,
      headers: headers,
    );
  }

  Future<http.Request> _buildRequest(
    String path, {
    required String method,
    Map<String, dynamic>? query,
    Object? body,
    required String accept,
  }) async {
    if (!path.startsWith('/')) {
      throw FlyNarwhalException('API path must start with "/"', path: path);
    }
    final isServerApi = path.startsWith(serverApiPrefix);
    final isMediaApi = path.startsWith(mediaApiPrefix);
    if (!isServerApi && !isMediaApi) {
      throw FlyNarwhalException(
        'unsupported API path: $path',
        path: path,
      );
    }

    final bodyText = body == null ? null : jsonEncode(body);
    final uri = Uri.parse('${_originFor(path)}$path').replace(
      queryParameters: query?.map((key, value) => MapEntry(key, '$value')),
    );

    final headers = <String, String>{
      'Accept': accept,
      'User-Agent': config.userAgent,
    };
    if (bodyText != null) {
      headers['Content-Type'] = 'application/json; charset=utf-8';
    }

    if (isServerApi) {
      headers.addAll(await _serverHeaders(
        path: path,
        method: method,
        query: query,
        bodyText: bodyText,
      ));
    } else {
      headers.addAll(_mediaHeaders(
        path: path,
        query: query,
        bodyText: bodyText,
      ));
    }

    final request = http.Request(method.toUpperCase(), uri);
    request.headers.addAll(headers);
    if (bodyText != null) {
      request.bodyBytes = utf8.encode(bodyText);
    }
    return request;
  }

  /// Origin used for a path. `/api/**` may point at a different server.
  String _originFor(String path) {
    return path.startsWith(serverApiPrefix)
        ? config.serverBaseUrl
        : config.baseUrl;
  }

  Future<Map<String, String>> _serverHeaders({
    required String path,
    required String method,
    Map<String, dynamic>? query,
    String? bodyText,
  }) async {
    final code = _code;
    final signKey = _signKey;
    if (code == null || signKey == null) {
      throw const UnsupportedAuthCodeException(
        'an FNK2 authorization code (FNK2_) is required for /api/** requests',
      );
    }

    final fnauth = generateFnauth(
      method: method,
      url: path,
      keyIdHex: code.keyIdHex,
      signKey: signKey,
      instanceId: instanceId,
      query: query,
      bodyText: bodyText,
    );
    final headers = <String, String>{
      'Fnauth': fnauth.header,
      'X-Fn-Instance-Id': instanceId,
      'Keyx': sdk_crypto.encodeBase64UrlNoPadding(keyx),
    };

    final signer = _signer;
    if (signer != null) {
      final message = buildFnwbMessage(
        method: method,
        url: path,
        ts: fnauth.ts,
        nonce: fnauth.nonce,
        dataJsonMd5: fnauth.dataJsonMd5,
        instanceId: instanceId,
        fnauthSig: fnauth.sig,
      );
      headers['Fnwb'] = 'v=2&sig=${signer.sign(message)}';
    }
    final clientVersion = config.clientVersion;
    if (clientVersion != null && clientVersion.isNotEmpty) {
      headers['X-Client-Version'] = clientVersion;
    }
    if (token.isNotEmpty) headers['Authorization'] = token;
    if (cookie.isNotEmpty) headers['Cookie'] = cookie;
    return headers;
  }

  Map<String, String> _mediaHeaders({
    required String path,
    Map<String, dynamic>? query,
    String? bodyText,
  }) {
    final authx = generateAuthx(path, query: query, bodyText: bodyText);
    final headers = <String, String>{
      'Authx': authx.header,
      'x-trim-client': trimClient,
      'x-trim-client-version': trimClientVersion,
    };
    final authCode = config.authCode.trim();
    if (authCode.isNotEmpty) {
      headers['Signx'] = generateSignx(
        path: path,
        authx: authx,
        authCode: authCode,
        query: query,
        bodyText: bodyText,
      );
    }
    if (token.isNotEmpty) headers['Authorization'] = token;
    if (cookie.isNotEmpty) headers['Cookie'] = cookie;
    return headers;
  }

  Future<ApiResponse> _decodeServerEnvelope(
    dynamic decoded,
    int status,
    Map<String, String> headers,
    String path,
  ) async {
    if (decoded is! Map) {
      throw FlyNarwhalHttpException(
        'unexpected /api response shape',
        httpStatus: status,
        path: path,
      );
    }
    final result = SmartAnalysisResult.fromJson(
      Map<String, dynamic>.from(decoded),
    );
    if (!result.isSuccess) {
      _throwForCode(result.code, result.msg, path);
    }
    dynamic data = result.data;
    if (result.encrypted == true && data is String) {
      final signKey = _signKey;
      if (signKey == null) {
        throw FlyNarwhalException(
          'encrypted response without an FNK2 code',
          path: path,
        );
      }
      final clear = await sdk_crypto.decryptResponseEnvelope(
        payloadBase64Url: data,
        signKey: signKey,
        keyx: keyx,
      );
      data = _parseDecryptedPayload(clear);
    }
    return ApiResponse(
      statusCode: status,
      code: result.code,
      message: result.msg,
      data: data,
      headers: headers,
    );
  }

  ApiResponse _decodeMediaEnvelope(
    dynamic decoded,
    int status,
    Map<String, String> headers,
    String path,
  ) {
    if (decoded is! Map) {
      return ApiResponse(
        statusCode: status,
        code: 0,
        message: '',
        data: decoded,
        headers: headers,
      );
    }
    final envelope = FnEnvelope.fromJson(Map<String, dynamic>.from(decoded));
    if (!envelope.isSuccess) {
      _throwForCode(envelope.code, envelope.msg, path);
    }
    return ApiResponse(
      statusCode: status,
      code: envelope.code,
      message: envelope.msg,
      data: envelope.data,
      headers: headers,
    );
  }

  /// Decrypted payloads are JSON text; `jsonDecode` also unwraps a JSON string
  /// such as the quoted version response.
  dynamic _parseDecryptedPayload(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      return text;
    }
  }

  dynamic _decodeJson(Uint8List bytes, String path) {
    try {
      return jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw FlyNarwhalHttpException(
        'response is not valid JSON',
        path: path,
      );
    }
  }

  void _throwForStatus(int status, Uint8List bytes, String path) {
    if (bytes.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(bytes));
        if (decoded is Map) {
          final code = decoded['code'];
          final msg = decoded['msg'] ?? decoded['message'];
          if (code is num && msg != null) {
            _throwForCode(code.toInt(), msg.toString(), path);
          }
        }
      } on FormatException {
        // Fall through to the HTTP error.
      }
    }
    throw FlyNarwhalHttpException(
      'HTTP $status',
      httpStatus: status,
      path: path,
    );
  }

  Never _throwForCode(int code, String message, String path) {
    final resolved = message.isEmpty ? 'request failed' : message;
    if (code == 4001) {
      throw ClientVersionTooLowException(resolved, path: path);
    }
    if (code >= 4101 && code <= 4107) {
      throw AuthCodeException(code, resolved, path: path);
    }
    if (code == 4108) {
      throw BuildProofRequiredException(resolved, path: path);
    }
    if (code == 4109) {
      throw LegacyAuthDisabledException(resolved, path: path);
    }
    throw FlyNarwhalException(resolved, code: code, path: path);
  }

  void _noteAuthHeaders(Map<String, String> headers) {
    final mode = headers['x-fn-auth-mode'] ?? headers['X-Fn-Auth-Mode'];
    if (mode == 'legacy') {
      config.onLegacyAuthMode?.call();
    }
    final status = headers['x-fn-auth-status'] ?? headers['X-Fn-Auth-Status'];
    if (status != null) {
      config.onLegacyAuthStatus?.call(int.tryParse(status));
    }
  }

  ServerUnreachableException _networkError(Object error, String path) {
    if (error is ServerUnreachableException) return error;
    if (error is SocketException ||
        error is http.ClientException ||
        error is TimeoutException) {
      return ServerUnreachableException(
        'server unreachable: $error',
        path: path,
      );
    }
    return ServerUnreachableException(
      'server unreachable: $error',
      path: path,
    );
  }

  /// Minimal SSE parser: accumulates `event:` / `data:` fields and dispatches
  /// on a blank line.
  Stream<SseEvent> _parseSse(Stream<List<int>> stream) async* {
    String? eventName;
    final dataLines = <String>[];
    await for (final line
        in stream.transform(utf8.decoder).transform(const LineSplitter())) {
      if (line.isEmpty) {
        if (eventName != null || dataLines.isNotEmpty) {
          yield SseEvent(
            event: eventName,
            data: dataLines.join('\n'),
          );
        }
        eventName = null;
        dataLines.clear();
        continue;
      }
      if (line.startsWith(':')) continue;
      if (line.startsWith('event:')) {
        eventName = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        dataLines.add(line.substring(5).trimLeft());
      }
    }
    if (eventName != null || dataLines.isNotEmpty) {
      yield SseEvent(event: eventName, data: dataLines.join('\n'));
    }
  }
}
