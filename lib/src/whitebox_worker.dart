import 'dart:async';
import 'dart:isolate';

import 'config.dart';
import 'errors.dart';
import 'whitebox.dart';

/// Owns a signer on a single isolate. Injected client signers do not use this.
class WhiteboxSigningWorker {
  WhiteboxSigningWorker._();

  final _replies = ReceivePort();
  final _pending = <int, Completer<String>>{};
  final _ready = Completer<void>();
  Isolate? _isolate;
  SendPort? _requests;
  int _nextId = 0;
  bool _closed = false;

  /// The factory must be sendable to an isolate. Loading completes before this
  /// future returns, so release clients cannot start without a usable library.
  static Future<WhiteboxSigningWorker> start(
    FutureOr<WhiteboxSignerLike> Function() load,
  ) async {
    final worker = WhiteboxSigningWorker._();
    worker._replies.listen(worker._handle);
    // Observe startup errors even if spawn itself fails before we await ready.
    unawaited(worker._ready.future.then<void>((_) {}, onError: (Object _) {}));
    try {
      final isolate = await Isolate.spawn(
        _serve,
        (worker._replies.sendPort, load),
        onError: worker._replies.sendPort,
        onExit: worker._replies.sendPort,
        errorsAreFatal: true,
        debugName: 'sdk-whitebox-signing',
      );
      worker._isolate = isolate;
      if (worker._closed) isolate.kill(priority: Isolate.immediate);
      await worker._ready.future;
      return worker;
    } catch (_) {
      worker.close();
      rethrow;
    }
  }

  static Future<WhiteboxSigningWorker> startDefault(String? path) => start(
    () async => (await loadWhiteboxSigner(mode: SdkMode.release, path: path))!,
  );

  Future<String> sign(String message) {
    if (_closed) return Future.error(StateError('Signing worker stopped'));
    final id = _nextId++;
    final result = Completer<String>();
    _pending[id] = result;
    _requests!.send((id, message));
    return result.future;
  }

  void _handle(dynamic event) {
    if (_closed) return;
    if (event is SendPort) {
      _requests = event;
      if (!_ready.isCompleted) _ready.complete();
    } else if (event is (int, String)) {
      _pending.remove(event.$1)?.complete(event.$2);
    } else if (event is (int, String, String, String)) {
      final error = _decodeError(event.$2, event.$3);
      _pending
          .remove(event.$1)
          ?.completeError(error, StackTrace.fromString(event.$4));
    } else if (event is (String, String, String)) {
      _fail(_decodeError(event.$1, event.$2), StackTrace.fromString(event.$3));
    } else {
      _fail(StateError('Signing worker exited unexpectedly'));
    }
  }

  void _fail(Object error, [StackTrace? stack]) {
    if (!_ready.isCompleted) _ready.completeError(error, stack);
    for (final result in _pending.values) {
      result.completeError(error, stack);
    }
    _pending.clear();
    close();
  }

  /// Stops immediately and rejects outstanding work. Safe to call repeatedly.
  void close() {
    if (_closed) return;
    _closed = true;
    final error = StateError('Signing worker stopped');
    if (!_ready.isCompleted) _ready.completeError(error);
    for (final result in _pending.values) {
      result.completeError(error);
    }
    _pending.clear();
    _isolate?.kill(priority: Isolate.immediate);
    _replies.close();
  }

  static Object _decodeError(String type, String message) => switch (type) {
    'unavailable' => WhiteboxUnavailableException(message),
    'signing' => WhiteboxSigningException(message),
    _ => StateError(message),
  };

  static (String, String, String) _encodeError(Object error, StackTrace stack) {
    final type = error is WhiteboxUnavailableException
        ? 'unavailable'
        : error is WhiteboxSigningException
        ? 'signing'
        : 'other';
    final message = error is FlyNarwhalException ? error.message : '$error';
    return (type, message, stack.toString());
  }

  static Future<void> _serve(
    (SendPort, FutureOr<WhiteboxSignerLike> Function()) args,
  ) async {
    final (reply, load) = args;
    try {
      final signer = await load();
      final requests = ReceivePort();
      reply.send(requests.sendPort);
      await for (final event in requests) {
        final (id, message) = event as (int, String);
        try {
          reply.send((id, signer.sign(message)));
        } catch (error, stack) {
          final (type, detail, trace) = _encodeError(error, stack);
          reply.send((id, type, detail, trace));
        }
      }
    } catch (error, stack) {
      reply.send(_encodeError(error, stack));
    }
  }
}
