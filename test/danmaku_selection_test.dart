import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

Danmaku _d(String text, double time) {
  return Danmaku(
      text: text, time: time, color: '#FFFFFF', border: false, mode: 1);
}

void main() {
  test('a non-zero episode accepts only its numeric key', () {
    final selection = selectDanmaku(
      {
        '1': [_d('episode one', 1)],
        '2': [_d('episode two', 2)],
      },
      episodeNumber: 2,
    );
    expect(selection.key, '2');
    expect(selection.usedLegacyFallback, isFalse);
    expect(selection.items.map((d) => d.text), ['episode two']);
  });

  test('a missing episode does not fall back to another episode', () {
    final selection = selectDanmaku(
      {
        '1': [_d('episode one', 1)],
        '2': [_d('episode two', 2)],
      },
      episodeNumber: 3,
    );
    expect(selection.key, isNull);
    expect(selection.items, isEmpty);
    expect(selection.usedLegacyFallback, isFalse);
  });

  test('an existing but empty episode key is reported and stays empty', () {
    final selection = selectDanmaku({'2': []}, episodeNumber: 2);
    expect(selection.key, '2');
    expect(selection.items, isEmpty);
    expect(selection.usedLegacyFallback, isFalse);
  });

  test('whole-work requests prefer the named default key', () {
    final selection = selectDanmaku(
      {
        'default': [_d('whole work', 3)],
        '0': [_d('legacy zero', 4)],
      },
      episodeNumber: 0,
    );
    expect(selection.key, 'default');
    expect(selection.usedLegacyFallback, isFalse);
    expect(selection.items.map((d) => d.text), ['whole work']);
  });

  test('an empty default key still wins over legacy keys', () {
    final selection = selectDanmaku(
      {
        'default': [],
        '0': [_d('legacy zero', 4)],
      },
      episodeNumber: 0,
      allowLegacyKeyFallback: true,
    );
    expect(selection.key, 'default');
    expect(selection.items, isEmpty);
    expect(selection.usedLegacyFallback, isFalse);
  });

  test('legacy zero/one fallback is opt-in', () {
    final disabled = selectDanmaku(
      {
        '0': [_d('legacy zero', 1)]
      },
      episodeNumber: 0,
    );
    expect(disabled.key, isNull);
    expect(disabled.items, isEmpty);
    expect(disabled.usedLegacyFallback, isFalse);

    final enabled = selectDanmaku(
      {
        '0': [_d('legacy zero', 1)]
      },
      episodeNumber: 0,
      allowLegacyKeyFallback: true,
    );
    expect(enabled.key, '0');
    expect(enabled.usedLegacyFallback, isTrue);
    expect(enabled.items.map((d) => d.text), ['legacy zero']);

    final one = selectDanmaku(
      {
        '1': [_d('legacy one', 1)]
      },
      episodeNumber: 0,
      allowLegacyKeyFallback: true,
    );
    expect(one.key, '1');
    expect(one.usedLegacyFallback, isTrue);
  });

  test('a single title-keyed payload is a legacy fallback when enabled', () {
    final enabled = selectDanmaku(
      {
        'Some Show': [_d('title keyed', 1)]
      },
      episodeNumber: 0,
      allowLegacyKeyFallback: true,
    );
    expect(enabled.key, 'Some Show');
    expect(enabled.usedLegacyFallback, isTrue);
    expect(enabled.items.map((d) => d.text), ['title keyed']);

    final disabled = selectDanmaku(
      {
        'Some Show': [_d('title keyed', 1)]
      },
      episodeNumber: 0,
    );
    expect(disabled.key, isNull);
    expect(disabled.items, isEmpty);
    expect(disabled.usedLegacyFallback, isFalse);
  });

  test('drops blank, negative, and non-finite times and sorts stably', () {
    final selection = selectDanmaku(
      {
        '3': [
          _d('   ', 5),
          _d('late', 9),
          _d('early', 1),
          _d('negative', -1),
          _d('infinite', double.infinity),
          _d('nan', double.nan),
          _d('tie-first', 2),
          _d('tie-second', 2),
        ],
      },
      episodeNumber: 3,
    );
    expect(
      selection.items.map((d) => d.text),
      ['early', 'tie-first', 'tie-second', 'late'],
    );
    expect(
      selection.items.map((d) => d.time),
      [1.0, 2.0, 2.0, 9.0],
    );
  });

  test('an empty payload selects nothing', () {
    final selection = selectDanmaku(
      const <String, List<Danmaku>>{},
      episodeNumber: 0,
      allowLegacyKeyFallback: true,
    );
    expect(selection.key, isNull);
    expect(selection.items, isEmpty);
    expect(selection.usedLegacyFallback, isFalse);
  });
}
