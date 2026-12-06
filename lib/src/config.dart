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

/// Client configuration for the FlyNarwhal server.
///
/// [serverBaseUrl] is the origin of the user's own FlyNarwhal server, e.g.
/// `http://nas.local:5365`.
class SdkConfig {
  SdkConfig({
    required String serverBaseUrl,
    this.authCode = '',
    this.instanceId,
    this.instanceIdClient,
    this.clientVersion,
    this.mode,
    this.whiteboxPath,
    this.whiteboxSigner,
    this.httpClient,
    this.userAgent = defaultUserAgent,
    this.connectTimeout = const Duration(seconds: 15),
    this.receiveTimeout = const Duration(seconds: 30),
    this.sseReceiveTimeout = const Duration(seconds: 240),
  }) : serverBaseUrl = _normalizeBaseUrl(serverBaseUrl);

  /// FlyNarwhal server origin.
  final String serverBaseUrl;

  /// Per-client FNK2 code. Required for every request.
  final String authCode;

  /// Full instance id, used as-is when provided. Leave unset to generate one
  /// from the host hardware in the client's
  /// `<device>[-<platform>][-<machine>]-<client>-<6hex>` format.
  final String? instanceId;

  /// Third segment of a generated instance id: the application name.
  ///
  /// In the FlyNarwhal client this segment is `fn`. Host applications may
  /// override it here; when unset or blank, the SDK resolves the host project's
  /// application name. Ignored when [instanceId] is set.
  final String? instanceIdClient;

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

  SdkMode get effectiveMode => mode ?? compiledDefaultMode();

  static String _normalizeBaseUrl(String value) {
    var normalized = value.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(
          value, 'serverBaseUrl', 'must not be empty');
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
