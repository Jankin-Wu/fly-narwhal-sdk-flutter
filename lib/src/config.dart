import 'package:http/http.dart' as http;

import 'constants.dart';

/// How the SDK signs FlyNarwhal `/api/**` requests.
///
/// - [release] (the default): every request carries the `Fnwb` build proof and
///   the selected white-box library must be bundled.
/// - [dev]: no `Fnwb` header and no white-box library. Everything else is
///   signed exactly like a release build.
enum SdkMode { dev, release }

/// The compile-time default. `--dart-define=FLY_SDK_MODE=dev` is the only way
/// to get [SdkMode.dev] without passing an explicit [SdkConfig.mode].
SdkMode compiledDefaultMode() {
  const raw = String.fromEnvironment('FLY_SDK_MODE', defaultValue: 'release');
  return raw.toLowerCase() == 'dev' ? SdkMode.dev : SdkMode.release;
}

typedef LegacyAuthStatusCallback = void Function(int? status);
typedef LegacyAuthModeCallback = void Function();

/// Client configuration.
///
/// [baseUrl] is the NAS origin used by `/v/api/v1/**`. [serverBaseUrl]
/// optionally points the FlyNarwhal `/api/**` surface at a different origin
/// (the official client keeps both on the same NAS by default).
class SdkConfig {
  SdkConfig({
    required String baseUrl,
    this.authCode = '',
    this.token = '',
    this.cookie = '',
    this.instanceId,
    this.clientVersion,
    this.mode,
    this.whiteboxPath,
    this.whiteboxSigner,
    this.httpClient,
    this.userAgent = defaultUserAgent,
    this.connectTimeout = const Duration(seconds: 15),
    this.receiveTimeout = const Duration(seconds: 30),
    this.sseReceiveTimeout = const Duration(seconds: 240),
    this.onLegacyAuthStatus,
    this.onLegacyAuthMode,
    String? serverBaseUrl,
  })  : baseUrl = _normalizeBaseUrl(baseUrl),
        serverBaseUrl = _normalizeBaseUrl(serverBaseUrl ?? baseUrl);

  /// NAS origin, e.g. `https://192.168.31.73:5666`.
  final String baseUrl;

  /// FlyNarwhal server origin; defaults to [baseUrl].
  final String serverBaseUrl;

  /// Per-client FNK2 code. Required for `/api/**`.
  final String authCode;

  /// fnOS session token used by `/v/api/v1/**`.
  final String token;

  /// Optional extra cookies; `Trim-MC-token` is added automatically after login.
  final String cookie;

  /// `<os>-<arch>-fn-<16hex>`; generated when absent.
  final String? instanceId;

  /// Sent as `X-Client-Version` when non-null. Leave unset to keep the server's
  /// legacy (no version gate) behavior; set it to the host app's version.
  final String? clientVersion;

  /// Explicit mode override. When null, [compiledDefaultMode] is used.
  final SdkMode? mode;

  /// Load the white-box library from this path instead of the bundled asset.
  final String? whiteboxPath;

  /// Injected signer for tests/embedding; bypasses white-box loading entirely.
  final WhiteboxSignerLike? whiteboxSigner;

  final http.Client? httpClient;
  final String userAgent;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final Duration sseReceiveTimeout;

  /// Receives `X-Fn-Auth-Status` (0/1) when a response carries it.
  final LegacyAuthStatusCallback? onLegacyAuthStatus;

  /// Fired when a response carries `X-Fn-Auth-Mode: legacy`.
  final LegacyAuthModeCallback? onLegacyAuthMode;

  SdkMode get effectiveMode => mode ?? compiledDefaultMode();

  static String _normalizeBaseUrl(String value) {
    var normalized = value.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(value, 'baseUrl', 'must not be empty');
    }
    if (!normalized.startsWith('http://') &&
        !normalized.startsWith('https://')) {
      normalized = 'https://$normalized';
    }
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }
}

/// Minimal signer contract so tests can inject a fake without FFI.
abstract interface class WhiteboxSignerLike {
  String sign(String message);
}
