import 'apis/danmu_api.dart' show danmakuWholeWorkKey;
import 'models/models.dart';

/// The danmaku list chosen for one episode, plus which payload key supplied it.
class DanmakuSelection {
  const DanmakuSelection({
    required this.items,
    required this.key,
    required this.usedLegacyFallback,
  });

  /// Selected, filtered, and stably sorted danmaku.
  final List<Danmaku> items;

  /// The payload key that was used, or null when nothing matched.
  final String? key;

  /// True when [key] came from the pre-2.0.0 compatibility fallbacks.
  final bool usedLegacyFallback;
}

/// Selects the current episode's danmaku from a `/api/danmu/get` payload.
///
/// Mirrors the player: a non-zero [episodeNumber] accepts only that numeric
/// key and never falls back to another episode. A whole-work request (`0`)
/// prefers the named whole-work key, then, only when
/// [allowLegacyKeyFallback] is set, the old `0` / `1` keys and finally a
/// single-entry payload keyed by title.
///
/// Selected entries drop blank text, non-finite times, and negative times,
/// then sort by time while preserving the original order of equal times.
DanmakuSelection selectDanmaku(
  Map<String, List<Danmaku>> payload, {
  required int episodeNumber,
  bool allowLegacyKeyFallback = false,
}) {
  if (episodeNumber != 0) {
    final key = episodeNumber.toString();
    final selected = payload[key];
    return DanmakuSelection(
      items: _normalizeAndSort(selected ?? const <Danmaku>[]),
      key: selected == null ? null : key,
      usedLegacyFallback: false,
    );
  }

  final wholeWork = payload[danmakuWholeWorkKey];
  if (wholeWork != null) {
    return DanmakuSelection(
      items: _normalizeAndSort(wholeWork),
      key: danmakuWholeWorkKey,
      usedLegacyFallback: false,
    );
  }

  if (!allowLegacyKeyFallback) {
    return const DanmakuSelection(
      items: <Danmaku>[],
      key: null,
      usedLegacyFallback: false,
    );
  }

  for (final legacyKey in const <String>['0', '1']) {
    final byEpisode = payload[legacyKey];
    if (byEpisode != null && byEpisode.isNotEmpty) {
      return DanmakuSelection(
        items: _normalizeAndSort(byEpisode),
        key: legacyKey,
        usedLegacyFallback: true,
      );
    }
  }

  if (payload.length == 1) {
    final entry = payload.entries.first;
    return DanmakuSelection(
      items: _normalizeAndSort(entry.value),
      key: entry.key,
      usedLegacyFallback: true,
    );
  }

  return const DanmakuSelection(
    items: <Danmaku>[],
    key: null,
    usedLegacyFallback: false,
  );
}

List<Danmaku> _normalizeAndSort(Iterable<Danmaku> items) {
  final indexed = <({Danmaku danmaku, int index})>[];
  var index = 0;
  for (final danmaku in items) {
    if (danmaku.text.trim().isNotEmpty &&
        danmaku.time.isFinite &&
        danmaku.time >= 0) {
      indexed.add((danmaku: danmaku, index: index));
    }
    index++;
  }
  indexed.sort((left, right) {
    final byTime = left.danmaku.time.compareTo(right.danmaku.time);
    return byTime != 0 ? byTime : left.index.compareTo(right.index);
  });
  return List<Danmaku>.unmodifiable(
    indexed.map((entry) => entry.danmaku),
  );
}
