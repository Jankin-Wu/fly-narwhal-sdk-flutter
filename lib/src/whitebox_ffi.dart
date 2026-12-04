import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'config.dart';
import 'errors.dart';

typedef _GetAbiVersionNative = Uint32 Function();
typedef _GetAbiVersionDart = int Function();
typedef _SignNative = Int32 Function(
  Pointer<Uint8> message,
  Size messageLength,
  Pointer<Uint8> output,
  Size capacity,
  Pointer<Size> outputLength,
);
typedef _SignDart = int Function(
  Pointer<Uint8> message,
  int messageLength,
  Pointer<Uint8> output,
  int capacity,
  Pointer<Size> outputLength,
);
typedef _ZeroizeNative = Void Function(Pointer<Uint8> buffer, Size length);
typedef _ZeroizeDart = void Function(Pointer<Uint8> buffer, int length);
typedef _LastErrorNative = Pointer<Utf8> Function();
typedef _LastErrorDart = Pointer<Utf8> Function();

/// Pure-Dart FFI binding to the private fly-narwhal-whitebox signer.
///
/// Kept free of Flutter imports so command-line tools and tests can load the
/// library directly; the asset-based loader lives in `whitebox.dart`.
class FfiWhiteboxSigner implements WhiteboxSignerLike {
  FfiWhiteboxSigner.open(String libraryPath)
      : _library = DynamicLibrary.open(libraryPath) {
    _getAbiVersion =
        _library.lookupFunction<_GetAbiVersionNative, _GetAbiVersionDart>(
      'fnwb_get_abi_version',
    );
    _sign = _library.lookupFunction<_SignNative, _SignDart>('fnwb_sign');
    _zeroize =
        _library.lookupFunction<_ZeroizeNative, _ZeroizeDart>('fnwb_zeroize');
    _lastErrorCode = _library.lookupFunction<_LastErrorNative, _LastErrorDart>(
      'fnwb_last_error_code',
    );
    if (_getAbiVersion() != abiVersion) {
      throw const WhiteboxUnavailableException(
        'Unsupported fly_narwhal_wb ABI version',
      );
    }
  }

  static const int abiVersion = 1;
  static const int _success = 0;
  static const int _bufferTooSmall = -1;
  static const int _signatureLength = 32;

  final DynamicLibrary _library;
  late final _GetAbiVersionDart _getAbiVersion;
  late final _SignDart _sign;
  late final _ZeroizeDart _zeroize;
  late final _LastErrorDart _lastErrorCode;

  @override
  String sign(String message) {
    final messageBytes = utf8.encode(message);
    final messagePointer = calloc<Uint8>(messageBytes.length);
    final outputLengthPointer = calloc<Size>();
    Pointer<Uint8>? outputPointer;
    try {
      messagePointer.asTypedList(messageBytes.length).setAll(0, messageBytes);

      final probe = _sign(
        messagePointer,
        messageBytes.length,
        nullptr,
        0,
        outputLengthPointer,
      );
      if (probe != _success) throw _signingError(probe);
      final requiredLength = outputLengthPointer.value;
      if (requiredLength != _signatureLength) {
        throw const WhiteboxSigningException(
          'Unexpected fly_narwhal_wb signature length',
        );
      }

      outputPointer = calloc<Uint8>(requiredLength);
      final code = _sign(
        messagePointer,
        messageBytes.length,
        outputPointer,
        requiredLength,
        outputLengthPointer,
      );
      if (code == _bufferTooSmall) {
        throw const WhiteboxSigningException(
          'Native white-box buffer size changed during signing',
        );
      }
      if (code != _success || outputLengthPointer.value != requiredLength) {
        throw _signingError(code);
      }
      return utf8.decode(
        outputPointer.asTypedList(requiredLength),
        allowMalformed: false,
      );
    } finally {
      if (outputPointer != null) {
        _zeroize(outputPointer, outputLengthPointer.value);
        calloc.free(outputPointer);
      }
      _zeroize(messagePointer, messageBytes.length);
      calloc.free(messagePointer);
      calloc.free(outputLengthPointer);
    }
  }

  WhiteboxSigningException _signingError(int code) {
    final pointer = _lastErrorCode();
    final detail = pointer == nullptr ? 'unknown' : pointer.toDartString();
    return WhiteboxSigningException(
      'White-box signing failed ($code): $detail',
    );
  }
}

/// Convenience used by CLI tools that only need a path.
WhiteboxSignerLike openWhiteboxSignerFromPath(String path) =>
    FfiWhiteboxSigner.open(path);

// Re-exported for callers that need to construct a typed buffer.
typedef WhiteboxBytes = Uint8List;
