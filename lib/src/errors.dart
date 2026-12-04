/// SDK exception hierarchy. Every server business error is surfaced with its
/// numeric `code`, matching the ResultCodes used by the FlyNarwhal server.
class FlyNarwhalException implements Exception {
  const FlyNarwhalException(this.message,
      {this.code, this.httpStatus, this.path});

  final String message;
  final int? code;
  final int? httpStatus;
  final String? path;

  @override
  String toString() {
    final buffer = StringBuffer('FlyNarwhalException');
    if (code != null) buffer.write('($code)');
    if (httpStatus != null) buffer.write(' [HTTP $httpStatus]');
    if (path != null) buffer.write(' $path');
    buffer.write(': $message');
    return buffer.toString();
  }
}

class SdkConfigException extends FlyNarwhalException {
  const SdkConfigException(super.message);
}

class ServerUnreachableException extends FlyNarwhalException {
  const ServerUnreachableException(super.message,
      {super.path, super.httpStatus});
}

class ClientVersionTooLowException extends FlyNarwhalException {
  const ClientVersionTooLowException(super.message, {super.path})
      : super(code: 4001);
}

class AuthCodeException extends FlyNarwhalException {
  const AuthCodeException(int code, super.message, {super.path})
      : super(code: code);
}

class BuildProofRequiredException extends FlyNarwhalException {
  const BuildProofRequiredException(super.message, {super.path})
      : super(code: 4108);
}

class LegacyAuthDisabledException extends FlyNarwhalException {
  const LegacyAuthDisabledException(super.message, {super.path})
      : super(code: 4109);
}

class UnsupportedAuthCodeException extends FlyNarwhalException {
  const UnsupportedAuthCodeException(super.message) : super(code: 4101);
}

class WhiteboxUnavailableException extends FlyNarwhalException {
  const WhiteboxUnavailableException(super.message);
}

class WhiteboxSigningException extends FlyNarwhalException {
  const WhiteboxSigningException(super.message);
}

class FlyNarwhalHttpException extends FlyNarwhalException {
  const FlyNarwhalHttpException(super.message, {super.httpStatus, super.path});
}
