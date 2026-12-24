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
import 'whitebox_worker.dart';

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

/// HTTP transport for the FlyNarwhal server's `/api/**` surface.
///
/// It owns FNK2/Fnauth signing, the optional Fnwb build proof, the response
/// envelope and SSE framing so the API classes stay thin.
class Transport {
  Transport({
    required this.config,
    required this.mode,
    required this.instanceId,
    required this._code,
    required this._signKey,
    required this._signer,
    this._signingWorker,
    Uint8List? keyx,
    http.Client? client,
  }) : _signingWorker = signingWorker,
       keyx = keyx ?? sdk_crypto.randomBytes(32),
       _client = client ?? http.Client();

  final SdkConfig config;
  final SdkMode mode;
  final String instanceId;
  final Fnk2Code? _code;
  final List<int>? _signKey;
  final WhiteboxSignerLike? _signer;
  final WhiteboxSigningWorker? _signingWorker;
  final http.Client _client;
  bool _closed = false;

  final Uint8List keyx;

  void close() {
    if (_closed) return;
    _closed = true;
    _signingWorker?.close();
    _client.close();
  }

  void _ensureOpen() {
    if (_closed) throw StateError('Client closed');
  }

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
    _ensureOpen();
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
    _ensureOpen();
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
    return await _decodeServerEnvelope(decoded, status, headers, path);
  }

  Future<http.Request> _buildRequest(
    String path, {
    required String method,
    Map<String, dynamic>? query,
    Object? body,
    required String accept,
  }) async {
    _ensureOpen();
    if (!path.startsWith('/')) {
      throw FlyNarwhalException('API path must start with "/"', path: path);
    }
    if (!path.startsWith(serverApiPrefix)) {
      throw FlyNarwhalException(
        'unsupported API path (only FlyNarwhal /api/** is supported): $path',
        path: path,
      );
    }

    final bodyText = body == null ? null : jsonEncode(body);
    final uri = Uri.parse('${config.serverBaseUrl}$path').replace(
      queryParameters: query?.map((key, value) => MapEntry(key, '$value')),
    );

    final headers = <String, String>{
      'Accept': accept,
      'User-Agent': config.userAgent,
    };
    if (bodyText != null) {
      headers['Content-Type'] = 'application/json; charset=utf-8';
    }
    headers.addAll(
      await _serverHeaders(
        path: path,
        method: method,
        query: query,
        bodyText: bodyText,
      ),
    );

    final request = http.Request(method.toUpperCase(), uri);
    request.headers.addAll(headers);
    if (bodyText != null) {
      request.bodyBytes = utf8.encode(bodyText);
    }
    return request;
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
    final worker = _signingWorker;
    if (signer != null || worker != null) {
      final message = buildFnwbMessage(
        method: method,
        url: path,
        ts: fnauth.ts,
        nonce: fnauth.nonce,
        dataJsonMd5: fnauth.dataJsonMd5,
        instanceId: instanceId,
        fnauthSig: fnauth.sig,
      );
      final signature = worker == null
          ? signer!.sign(message)
          : await worker.sign(message);
      headers['Fnwb'] = 'v=2&sig=$signature';
    }
    final clientVersion = config.clientVersion;
    if (clientVersion != null && clientVersion.isNotEmpty) {
      headers['X-Client-Version'] = clientVersion;
    }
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
      throw FlyNarwhalHttpException('response is not valid JSON', path: path);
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
    return ServerUnreachableException('server unreachable: $error', path: path);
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
          yield SseEvent(event: eventName, data: dataLines.join('\n'));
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
