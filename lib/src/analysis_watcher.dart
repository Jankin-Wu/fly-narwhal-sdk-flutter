import 'dart:async';

import 'endpoints.dart';
import 'error_classifier.dart';
import 'errors.dart';
import 'models/models.dart';

/// What `/api/analysis/status` is asked about.
///
/// The server only distinguishes seasons and episodes; a TV's state is
/// observed through its seasons.
enum AnalysisTargetType {
  season('SEASON'),
  episode('EPISODE');

  const AnalysisTargetType(this.wireValue);

  /// The exact value sent to the server.
  final String wireValue;
}

/// The low-level analysis calls the watcher needs.
abstract interface class AnalysisWatcherSource {
  Future<AnalysisStatus?> status({
    String type = 'SEASON',
    required String guid,
  });

  Future<EpisodeSegments> segments(String episodeGuid);
}

class AnalysisWatchOptions {
  const AnalysisWatchOptions({
    this.pollInterval = const Duration(seconds: 10),
    this.timeout,
    this.startupGracePolls = 0,
    this.loadSegmentsOnSuccess = true,
  });

  /// Delay between status requests.
  final Duration pollInterval;

  /// Overall watch deadline. Null means no deadline.
  final Duration? timeout;

  /// How many times to keep polling when a forced submission has not reached a
  /// running state yet. Mirrors the player's `startupRetryCount`.
  final int startupGracePolls;

  /// Fetch segments once an episode reaches a terminal non-failed state.
  final bool loadSegmentsOnSuccess;
}

class AnalysisSnapshot {
  const AnalysisSnapshot({
    required this.type,
    required this.guid,
    required this.status,
    required this.isTerminal,
    this.segments,
    this.error,
  });

  final AnalysisTargetType type;
  final String guid;

  /// Null when the server has no record for this target.
  final AnalysisStatus? status;

  final EpisodeSegments? segments;
  final bool isTerminal;

  /// Set on a terminal failure, including a `FAILED` analysis status.
  final Object? error;
}

class VersionGateResult {
  const VersionGateResult({required this.ok, this.message});

  final bool ok;

  /// The server's client-version message when [ok] is false.
  final String? message;
}

/// Polls analysis status until a terminal state, optionally loading segments.
///
/// Network and request-timeout errors are retried; auth, business, and other
/// non-retryable errors end the stream with [AnalysisSnapshot.error].
class AnalysisWatcher {
  AnalysisWatcher(this._source);

  final AnalysisWatcherSource _source;

  Stream<AnalysisSnapshot> watch({
    required AnalysisTargetType type,
    required String guid,
    AnalysisWatchOptions options = const AnalysisWatchOptions(),
  }) {
    final session = _WatchSession();
    late final StreamController<AnalysisSnapshot> controller;
    controller = StreamController<AnalysisSnapshot>(
      onListen: () {
        unawaited(_run(session, controller, type, guid, options));
      },
      onCancel: session.cancel,
    );
    return controller.stream;
  }

  Future<AnalysisSnapshot> waitForCompletion({
    required AnalysisTargetType type,
    required String guid,
    AnalysisWatchOptions options = const AnalysisWatchOptions(),
  }) async {
    await for (final snapshot in watch(
      type: type,
      guid: guid,
      options: options,
    )) {
      if (snapshot.isTerminal) return snapshot;
    }
    throw StateError('analysis watch ended without a terminal snapshot');
  }

  /// Probes the server's minimum-client-version gate.
  ///
  /// The gate runs before request validation on every non-config endpoint, so
  /// a status query with an empty guid answers 4001 when the configured
  /// [SdkConfig.clientVersion] is too low. Any other failure means the gate did
  /// not reject this client and is reported as `ok`.
  Future<VersionGateResult> checkClientVersion() async {
    try {
      await _source.status(
        type: AnalysisTargetType.season.wireValue,
        guid: '',
      );
      return const VersionGateResult(ok: true);
    } catch (error) {
      final info = classifyFlyNarwhalError(error);
      if (info.kind == FlyNarwhalErrorKind.clientVersion) {
        return VersionGateResult(ok: false, message: info.message);
      }
      return const VersionGateResult(ok: true);
    }
  }

  Future<void> _run(
    _WatchSession session,
    StreamController<AnalysisSnapshot> controller,
    AnalysisTargetType type,
    String guid,
    AnalysisWatchOptions options,
  ) async {
    final deadline =
        options.timeout == null ? null : DateTime.now().add(options.timeout!);
    var observedRunning = false;
    var graceRemaining = options.startupGracePolls;
    AnalysisStatus? lastStatus;

    try {
      while (!session.cancelled) {
        if (deadline != null && !DateTime.now().isBefore(deadline)) {
          _emit(
            session,
            controller,
            AnalysisSnapshot(
              type: type,
              guid: guid,
              status: lastStatus,
              isTerminal: true,
              error: TimeoutException(
                'analysis watch timed out after ${options.timeout}',
              ),
            ),
          );
          return;
        }

        AnalysisStatus? status;
        try {
          status = await _source.status(type: type.wireValue, guid: guid);
          if (session.cancelled) return;
          lastStatus = status;

          if (status?.isRunning ?? false) {
            observedRunning = true;
          }

          if (!observedRunning && graceRemaining > 0) {
            graceRemaining--;
            _emit(
              session,
              controller,
              AnalysisSnapshot(
                type: type,
                guid: guid,
                status: status,
                isTerminal: false,
              ),
            );
          } else if (status == null || !status.isRunning) {
            final segments = await _loadSegments(type, guid, status, options);
            if (session.cancelled) return;
            _emit(
              session,
              controller,
              AnalysisSnapshot(
                type: type,
                guid: guid,
                status: status,
                segments: segments,
                isTerminal: true,
                error: status == AnalysisStatus.failed
                    ? FlyNarwhalException(
                        'analysis failed for $guid',
                        path: ServerEndpoints.analysisStatus,
                      )
                    : null,
              ),
            );
            return;
          } else {
            _emit(
              session,
              controller,
              AnalysisSnapshot(
                type: type,
                guid: guid,
                status: status,
                isTerminal: false,
              ),
            );
          }
        } catch (error) {
          if (session.cancelled) return;
          final info = classifyFlyNarwhalError(error);
          if (!info.retryable) {
            _emit(
              session,
              controller,
              AnalysisSnapshot(
                type: type,
                guid: guid,
                status: lastStatus,
                isTerminal: true,
                error: error,
              ),
            );
            return;
          }
        }

        final remaining = deadline?.difference(DateTime.now());
        if (remaining != null && remaining <= Duration.zero) {
          _emit(
            session,
            controller,
            AnalysisSnapshot(
              type: type,
              guid: guid,
              status: lastStatus,
              isTerminal: true,
              error: TimeoutException(
                'analysis watch timed out after ${options.timeout}',
              ),
            ),
          );
          return;
        }
        final wait = remaining != null && remaining < options.pollInterval
            ? remaining
            : options.pollInterval;
        await session.delay(wait);
      }
    } finally {
      if (!controller.isClosed) {
        await controller.close();
      }
    }
  }

  Future<EpisodeSegments?> _loadSegments(
    AnalysisTargetType type,
    String guid,
    AnalysisStatus? status,
    AnalysisWatchOptions options,
  ) {
    if (!options.loadSegmentsOnSuccess ||
        type != AnalysisTargetType.episode ||
        status == null ||
        status == AnalysisStatus.failed) {
      return Future.value(null);
    }
    return _source.segments(guid);
  }

  void _emit(
    _WatchSession session,
    StreamController<AnalysisSnapshot> controller,
    AnalysisSnapshot snapshot,
  ) {
    if (!session.cancelled && !controller.isClosed) {
      controller.add(snapshot);
    }
  }
}

class _WatchSession {
  bool cancelled = false;
  Timer? _timer;
  Completer<void>? _pendingDelay;

  void cancel() {
    cancelled = true;
    _timer?.cancel();
    _timer = null;
    final pending = _pendingDelay;
    _pendingDelay = null;
    if (pending != null && !pending.isCompleted) {
      pending.complete();
    }
  }

  Future<void> delay(Duration duration) {
    if (cancelled) return Future.value();
    final completer = Completer<void>();
    _pendingDelay = completer;
    _timer = Timer(duration, () {
      if (!completer.isCompleted) completer.complete();
    });
    return completer.future.whenComplete(() {
      if (identical(_pendingDelay, completer)) {
        _pendingDelay = null;
        _timer = null;
      }
    });
  }
}
