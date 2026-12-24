import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';
import 'package:flynarwhal_sdk/src/whitebox_worker.dart';

class _Signer implements WhiteboxSignerLike {
  int count = 0;

  @override
  String sign(String message) {
    if (message == 'error') {
      throw const WhiteboxSigningException('test failure');
    }
    if (message == 'exit') Isolate.exit();
    if (message == 'slow') {
      final until = DateTime.now().add(const Duration(seconds: 2));
      while (DateTime.now().isBefore(until)) {}
    }
    return '${++count}:$message';
  }
}

WhiteboxSignerLike _loadSigner() => _Signer();
WhiteboxSignerLike _failLoad() =>
    throw const WhiteboxUnavailableException('load failure');

void main() {
  test('loads once and serializes concurrent requests', () async {
    final worker = await WhiteboxSigningWorker.start(_loadSigner);
    addTearDown(worker.close);
    final results = await Future.wait(
      List.generate(20, (i) => worker.sign('$i')),
    );
    expect(results, List.generate(20, (i) => '${i + 1}:$i'));
  });

  test(
    'preserves startup and signing errors and continues after failure',
    () async {
      await expectLater(
        WhiteboxSigningWorker.start(_failLoad),
        throwsA(isA<WhiteboxUnavailableException>()),
      );
      final worker = await WhiteboxSigningWorker.start(_loadSigner);
      addTearDown(worker.close);
      await expectLater(
        worker.sign('error'),
        throwsA(isA<WhiteboxSigningException>()),
      );
      expect(await worker.sign('ok'), '1:ok');
    },
  );

  test('close rejects pending and future work, and is idempotent', () async {
    final worker = await WhiteboxSigningWorker.start(_loadSigner);
    final pending = worker.sign('slow');
    final check = expectLater(pending, throwsStateError);
    worker.close();
    worker.close();
    await check;
    await expectLater(worker.sign('later'), throwsStateError);
  });

  test('unexpected isolate exit rejects pending and future work', () async {
    final worker = await WhiteboxSigningWorker.start(_loadSigner);
    addTearDown(worker.close);
    final first = worker.sign('exit');
    final second = worker.sign('later');
    await Future.wait([
      expectLater(first, throwsStateError),
      expectLater(second, throwsStateError),
    ]);
    await expectLater(worker.sign('after exit'), throwsStateError);
  });
}
