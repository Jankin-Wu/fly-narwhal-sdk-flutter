import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'errors.dart';

/// A stable, non-localized category for an SDK or server error.
enum FlyNarwhalErrorKind {
  config,
  network,
  authCode,
  clientVersion,
  buildProof,
  legacyAuthDisabled,
  unsupportedFeature,
  http,
  business,
  unknown,
}

/// The classification callers use to decide between retrying, prompting an
/// upgrade, and surfacing a server message.
class FlyNarwhalErrorInfo {
  const FlyNarwhalErrorInfo({
    required this.kind,
    required this.retryable,
    required this.message,
    this.code,
    this.httpStatus,
  });

  final FlyNarwhalErrorKind kind;
  final int? code;
  final int? httpStatus;
  final bool retryable;

  /// The server's own message, never a localized string.
  final String message;

  @override
  String toString() {
    final buffer = StringBuffer('FlyNarwhalErrorInfo(${kind.name}');
    if (code != null) buffer.write(', code: $code');
    if (httpStatus != null) buffer.write(', httpStatus: $httpStatus');
    buffer.write(', retryable: $retryable, message: $message)');
    return buffer.toString();
  }
}

/// Classifies [error] without translating or rewriting its message.
///
/// [unsupportedPaths] lists feature endpoints that may answer 404 on older
/// servers; a 404 on one of those paths becomes
/// [FlyNarwhalErrorKind.unsupportedFeature] instead of a generic HTTP error.
FlyNarwhalErrorInfo classifyFlyNarwhalError(
  Object error, {
  Set<String>? unsupportedPaths,
}) {
  if (error is ServerUnreachableException ||
      error is TimeoutException ||
      error is SocketException ||
      error is http.ClientException) {
    return FlyNarwhalErrorInfo(
      kind: FlyNarwhalErrorKind.network,
      retryable: true,
      message: _messageOf(error),
    );
  }

  if (error is SdkConfigException ||
      error is WhiteboxUnavailableException ||
      error is WhiteboxSigningException) {
    return FlyNarwhalErrorInfo(
      kind: FlyNarwhalErrorKind.config,
      retryable: false,
      message: _messageOf(error),
    );
  }

  if (error is ClientVersionTooLowException) {
    return FlyNarwhalErrorInfo(
      kind: FlyNarwhalErrorKind.clientVersion,
      code: error.code,
      httpStatus: error.httpStatus,
      retryable: false,
      message: error.message,
    );
  }

  if (error is AuthCodeException) {
    return FlyNarwhalErrorInfo(
      kind: FlyNarwhalErrorKind.authCode,
      code: error.code,
      httpStatus: error.httpStatus,
      retryable: false,
      message: error.message,
    );
  }

  if (error is UnsupportedAuthCodeException) {
    return FlyNarwhalErrorInfo(
      kind: FlyNarwhalErrorKind.authCode,
      code: error.code,
      httpStatus: error.httpStatus,
      retryable: false,
      message: error.message,
    );
  }

  if (error is BuildProofRequiredException) {
    return FlyNarwhalErrorInfo(
      kind: FlyNarwhalErrorKind.buildProof,
      code: error.code,
      httpStatus: error.httpStatus,
      retryable: false,
      message: error.message,
    );
  }

  if (error is LegacyAuthDisabledException) {
    return FlyNarwhalErrorInfo(
      kind: FlyNarwhalErrorKind.legacyAuthDisabled,
      code: error.code,
      httpStatus: error.httpStatus,
      retryable: false,
      message: error.message,
    );
  }

  if (error is FlyNarwhalHttpException) {
    final status = error.httpStatus;
    final isUnsupported = status == 404 &&
        error.path != null &&
        (unsupportedPaths?.contains(error.path) ?? false);
    return FlyNarwhalErrorInfo(
      kind: isUnsupported
          ? FlyNarwhalErrorKind.unsupportedFeature
          : FlyNarwhalErrorKind.http,
      code: error.code,
      httpStatus: status,
      retryable: !isUnsupported && status != null && status >= 500,
      message: error.message,
    );
  }

  if (error is FlyNarwhalException) {
    final code = error.code;
    if (code == 4001) {
      return FlyNarwhalErrorInfo(
        kind: FlyNarwhalErrorKind.clientVersion,
        code: code,
        httpStatus: error.httpStatus,
        retryable: false,
        message: error.message,
      );
    }
    if (code != null && code >= 4101 && code <= 4107) {
      return FlyNarwhalErrorInfo(
        kind: FlyNarwhalErrorKind.authCode,
        code: code,
        httpStatus: error.httpStatus,
        retryable: false,
        message: error.message,
      );
    }
    if (code == 4108) {
      return FlyNarwhalErrorInfo(
        kind: FlyNarwhalErrorKind.buildProof,
        code: code,
        httpStatus: error.httpStatus,
        retryable: false,
        message: error.message,
      );
    }
    if (code == 4109) {
      return FlyNarwhalErrorInfo(
        kind: FlyNarwhalErrorKind.legacyAuthDisabled,
        code: code,
        httpStatus: error.httpStatus,
        retryable: false,
        message: error.message,
      );
    }
    if (code != null) {
      return FlyNarwhalErrorInfo(
        kind: FlyNarwhalErrorKind.business,
        code: code,
        httpStatus: error.httpStatus,
        retryable: false,
        message: error.message,
      );
    }
    final status = error.httpStatus;
    if (status != null) {
      final isUnsupported = status == 404 &&
          error.path != null &&
          (unsupportedPaths?.contains(error.path) ?? false);
      return FlyNarwhalErrorInfo(
        kind: isUnsupported
            ? FlyNarwhalErrorKind.unsupportedFeature
            : FlyNarwhalErrorKind.http,
        code: error.code,
        httpStatus: status,
        retryable: !isUnsupported && status >= 500,
        message: error.message,
      );
    }
  }

  return FlyNarwhalErrorInfo(
    kind: FlyNarwhalErrorKind.unknown,
    retryable: false,
    message: _messageOf(error),
  );
}

String _messageOf(Object error) {
  if (error is FlyNarwhalException) return error.message;
  return error.toString();
}
