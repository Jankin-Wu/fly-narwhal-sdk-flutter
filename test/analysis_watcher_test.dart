import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

class _FakeAnalysisSource implements AnalysisWatcherSource {
  _FakeAnalysisSource(this.statuses, {this.segmentsValue});

  final List<Object?> statuses;
  final EpisodeSegments? segmentsValue;

  int statusCalls = 0;
  int segmentCalls = 0;
  final List<String> requestedTypes = <String>[];
  final List<String> requestedGuids = <String>[];

  @override
  Future<AnalysisStatus?> status({
    String type = 'SEASON',
    required String guid,
  }) async {
    statusCalls++;
    requestedTypes.add(type);
    requestedGuids.add(guid);
    final index = statusCalls - 1;
    final value = index < statuses.length ? statuses[index] : statuses.last;
    if (value is Exception) throw value;
    return value as AnalysisStatus?;
  }

  @override
  Future<EpisodeSegments> segments(String episodeGuid) async {
    segmentCalls++;
    return segmentsValue ?? const EpisodeSegments(raw: {});
  }
}

void main() {
  const fastPoll = AnalysisWatchOptions(
    pollInterval: Duration(milliseconds: 1),
  );

  test('polls PENDING -> IN_PROGRESS -> COMPLETED and loads segments',
      () async {
    final source = _FakeAnalysisSource(
      [
        AnalysisStatus.pending,
        AnalysisStatus.inProgress,
        AnalysisStatus.completed,
      ],
      segmentsValue: const EpisodeSegments(
        intro: EpisodeSegment(start: 5, end: 30, valid: true),
        raw: {},
      ),
    );
    final watcher = AnalysisWatcher(source);

    final snapshots = await watcher
        .watch(
          type: AnalysisTargetType.episode,
          guid: 'episode-guid',
          options: fastPoll,
        )
        .toList();

    expect(
      snapshots.map((snapshot) => snapshot.status),
      [
        AnalysisStatus.pending,
        AnalysisStatus.inProgress,
        AnalysisStatus.completed,
      ],
    );
    expect(snapshots.map((snapshot) => snapshot.isTerminal), [
      false,
      false,
      true,
    ]);
    expect(snapshots.last.segments, isNotNull);
    expect(snapshots.last.segments!.intro!.start, 5);
    expect(snapshots.last.error, isNull);
    expect(source.statusCalls, 3);
    expect(source.segmentCalls, 1);
    expect(source.requestedTypes.toSet(), {'EPISODE'});
    expect(source.requestedGuids.toSet(), {'episode-guid'});
  });

  test('a season terminal snapshot does not request episode segments',
      () async {
    final source = _FakeAnalysisSource([AnalysisStatus.completed]);
    final watcher = AnalysisWatcher(source);

    final snapshot = await watcher.waitForCompletion(
      type: AnalysisTargetType.season,
      guid: 'season-guid',
      options: fastPoll,
    );

    expect(snapshot.isTerminal, isTrue);
    expect(snapshot.segments, isNull);
    expect(source.segmentCalls, 0);
    expect(source.requestedTypes.single, 'SEASON');
  });

  test('FAILED is terminal and carries an error without loading segments',
      () async {
    final source = _FakeAnalysisSource([
      AnalysisStatus.inProgress,
      AnalysisStatus.failed,
    ]);
    final watcher = AnalysisWatcher(source);

    final snapshot = await watcher.waitForCompletion(
      type: AnalysisTargetType.episode,
      guid: 'episode-guid',
      options: fastPoll,
    );

    expect(snapshot.status, AnalysisStatus.failed);
    expect(snapshot.isTerminal, isTrue);
    expect(snapshot.error, isA<FlyNarwhalException>());
    expect(snapshot.segments, isNull);
    expect(source.segmentCalls, 0);
  });

  test('PARTIAL_SUCCESS is terminal and still loads segments', () async {
    final source = _FakeAnalysisSource([AnalysisStatus.partialSuccess]);
    final watcher = AnalysisWatcher(source);

    final snapshot = await watcher.waitForCompletion(
      type: AnalysisTargetType.episode,
      guid: 'episode-guid',
      options: fastPoll,
    );

    expect(snapshot.status, AnalysisStatus.partialSuccess);
    expect(snapshot.isTerminal, isTrue);
    expect(snapshot.error, isNull);
    expect(source.segmentCalls, 1);
  });

  test('startupGracePolls keeps polling through early non-running states',
      () async {
    final source = _FakeAnalysisSource([
      AnalysisStatus.completed,
      AnalysisStatus.completed,
      AnalysisStatus.completed,
    ]);
    final watcher = AnalysisWatcher(source);

    final snapshots = await watcher
        .watch(
          type: AnalysisTargetType.season,
          guid: 'season-guid',
          options: const AnalysisWatchOptions(
            pollInterval: Duration(milliseconds: 1),
            startupGracePolls: 2,
          ),
        )
        .toList();

    expect(snapshots.length, 3);
    expect(snapshots.map((snapshot) => snapshot.isTerminal), [
      false,
      false,
      true,
    ]);
    expect(source.statusCalls, 3);
  });

  test('startup grace ends once a running state is observed', () async {
    final source = _FakeAnalysisSource([
      AnalysisStatus.inProgress,
      AnalysisStatus.completed,
    ]);
    final watcher = AnalysisWatcher(source);

    final snapshots = await watcher
        .watch(
          type: AnalysisTargetType.season,
          guid: 'season-guid',
          options: const AnalysisWatchOptions(
            pollInterval: Duration(milliseconds: 1),
            startupGracePolls: 5,
          ),
        )
        .toList();

    expect(snapshots.length, 2);
    expect(snapshots.last.isTerminal, isTrue);
    expect(source.statusCalls, 2);
  });

  test('retries retryable network errors and then completes', () async {
    final source = _FakeAnalysisSource([
      const ServerUnreachableException('down'),
      AnalysisStatus.inProgress,
      AnalysisStatus.completed,
    ]);
    final watcher = AnalysisWatcher(source);

    final snapshots = await watcher
        .watch(
          type: AnalysisTargetType.episode,
          guid: 'episode-guid',
          options: fastPoll,
        )
        .toList();

    expect(snapshots.map((snapshot) => snapshot.status), [
      AnalysisStatus.inProgress,
      AnalysisStatus.completed,
    ]);
    expect(source.statusCalls, 3);
    expect(source.segmentCalls, 1);
  });

  test('a non-retryable error ends the stream with the error', () async {
    final source = _FakeAnalysisSource([
      const AuthCodeException(4103, 'code disabled'),
    ]);
    final watcher = AnalysisWatcher(source);

    final snapshots = await watcher
        .watch(
          type: AnalysisTargetType.episode,
          guid: 'episode-guid',
          options: fastPoll,
        )
        .toList();

    expect(snapshots.length, 1);
    expect(snapshots.single.isTerminal, isTrue);
    expect(snapshots.single.error, isA<AuthCodeException>());
    expect(source.statusCalls, 1);
  });

  test('cancelling stops further status requests', () async {
    final source = _FakeAnalysisSource([AnalysisStatus.pending]);
    final watcher = AnalysisWatcher(source);
    final firstSnapshot = Completer<void>();

    final subscription = watcher
        .watch(
      type: AnalysisTargetType.episode,
      guid: 'episode-guid',
      options: const AnalysisWatchOptions(
        pollInterval: Duration(milliseconds: 20),
      ),
    )
        .listen((_) {
      if (!firstSnapshot.isCompleted) firstSnapshot.complete();
    });

    await firstSnapshot.future;
    await subscription.cancel();
    final callsAfterCancel = source.statusCalls;
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(source.statusCalls, callsAfterCancel);
  });

  test('waitForCompletion returns the terminal snapshot', () async {
    final source = _FakeAnalysisSource([
      AnalysisStatus.pending,
      AnalysisStatus.completed,
    ]);
    final watcher = AnalysisWatcher(source);

    final snapshot = await watcher.waitForCompletion(
      type: AnalysisTargetType.episode,
      guid: 'episode-guid',
      options: fastPoll,
    );

    expect(snapshot.status, AnalysisStatus.completed);
    expect(snapshot.isTerminal, isTrue);
    expect(snapshot.segments, isNotNull);
  });

  test('the overall timeout ends the watch with a timeout error', () async {
    final source = _FakeAnalysisSource([AnalysisStatus.pending]);
    final watcher = AnalysisWatcher(source);

    final snapshots = await watcher
        .watch(
          type: AnalysisTargetType.episode,
          guid: 'episode-guid',
          options: const AnalysisWatchOptions(
            pollInterval: Duration(milliseconds: 2),
            timeout: Duration(milliseconds: 15),
            loadSegmentsOnSuccess: false,
          ),
        )
        .toList();

    expect(snapshots.last.isTerminal, isTrue);
    expect(snapshots.last.status, AnalysisStatus.pending);
    expect(snapshots.last.error, isA<TimeoutException>());
  });

  test('checkClientVersion reports 4001 and tolerates other probe failures',
      () async {
    final tooLow = AnalysisWatcher(
      _FakeAnalysisSource([
        const ClientVersionTooLowException('please upgrade'),
      ]),
    );
    final rejected = await tooLow.checkClientVersion();
    expect(rejected.ok, isFalse);
    expect(rejected.message, 'please upgrade');

    final source = _FakeAnalysisSource([
      const FlyNarwhalException('guid required', code: 500),
    ]);
    final watcher = AnalysisWatcher(source);
    final allowed = await watcher.checkClientVersion();
    expect(allowed.ok, isTrue);
    expect(source.requestedTypes.single, 'SEASON');
    expect(source.requestedGuids.single, '');
  });
}
