import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

Map<String, dynamic> loadVectors() {
  for (final candidate in <String>[
    '../conformance/vectors.json',
    'conformance/vectors.json',
    '../../conformance/vectors.json',
  ]) {
    final file = File(candidate);
    if (file.existsSync()) {
      return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    }
  }
  throw StateError('conformance/vectors.json not found');
}

void main() {
  final vectors = loadVectors();

  test('dataJsonMd5 matches the cross-language golden vectors', () {
    expect(buildDataJsonMd5(), vectors['dataJsonMd5']['empty']);
    expect(
      buildDataJsonMd5(
        query: Map<String, dynamic>.from(
          vectors['dataJsonMd5']['sortedQuery']['input'] as Map,
        ),
      ),
      vectors['dataJsonMd5']['sortedQuery']['md5'],
    );
  });

  test('FNK2 key id and derived signing key match', () async {
    final fnk2 = vectors['fnk2'] as Map<String, dynamic>;
    final code = Fnk2Code.tryParse(fnk2['code'] as String)!;
    expect(code.keyIdHex, fnk2['keyIdHex']);
    final signKey = await code.deriveSignKey();
    expect(
      signKey.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
      fnk2['signKeyHex'],
    );
  });

  test('Fnauth signature matches the golden vector', () async {
    final fnk2 = vectors['fnk2'] as Map<String, dynamic>;
    final fnauth = vectors['fnauth'] as Map<String, dynamic>;
    final code = Fnk2Code.tryParse(fnk2['code'] as String)!;
    final signKey = await code.deriveSignKey();
    final signature = generateFnauth(
      method: fnauth['method'] as String,
      url: fnauth['url'] as String,
      keyIdHex: code.keyIdHex,
      signKey: signKey,
      instanceId: fnauth['instanceId'] as String,
      ts: fnauth['ts'] as String,
      nonce: fnauth['nonce'] as String,
    );
    expect(signature.sig, fnauth['expectedHex']);
    expect(signature.header, contains('keyid=${fnk2['keyIdHex']}'));
  });

  test('FNWB2 canonical message matches the golden vector', () {
    expect(
      buildFnwbMessage(
        method: 'GET',
        url: '/api/danmu/get',
        ts: '1731000000000',
        nonce: '00112233445566778899aabbccddeeff',
        dataJsonMd5: 'bea65d55300ad20387d9fcf8b69d050a',
        instanceId: 'macos-arm64-fn-0123456789abcdef',
        fnauthSig:
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      ),
      vectors['fnwbMessage'],
    );
  });

  test('cron validation matches the cross-language golden vectors', () {
    final cron = vectors['cron'] as Map<String, dynamic>;
    for (final raw in cron['cases'] as List<dynamic>) {
      final c = raw as Map<String, dynamic>;
      final expression = c['expression'] as String;
      final valid = c['valid'] as bool;
      expect(
        CronExpression.isValid(expression),
        valid,
        reason: 'valid mismatch for "$expression"',
      );
      if (valid) {
        final parsed = CronExpression.parse(expression);
        expect(parsed.fields.length, c['fields']);
        expect(
          parsed.describe(),
          c['description'],
          reason: 'description mismatch for "$expression"',
        );
      } else {
        final check = CronValidation.check(expression);
        expect(check.valid, isFalse);
        expect(check.reason, c['reason'], reason: 'reason for "$expression"');
        expect(
          () => CronExpression.parse(expression),
          throwsA(isA<CronFormatException>()),
        );
      }
    }
  });

  test('thumbnail frame mapping matches the cross-language golden vectors', () {
    for (final raw in vectors['thumbnailFrame'] as List<dynamic>) {
      final c = raw as Map<String, dynamic>;
      final status = ThumbnailStatus.fromJson({
        'guid': 'vector',
        'status': 'COMPLETED',
        'stale': c['stale'] ?? false,
        'intervalMs': c['intervalMs'],
        'thumbWidth': c['thumbWidth'],
        'thumbHeight': c['thumbHeight'],
        'tileCols': c['tileCols'],
        'tileRows': c['tileRows'],
        'sheetCount': c['sheetCount'],
        'durationMs': c['durationMs'],
        'generation': c['generation'],
      });
      final frame = ThumbnailLayout.frameAt(
        status,
        c['timestampMs'] as int,
      );
      final reason = 'frame mapping mismatch for ${c['name']}';
      if (c['frameIdx'] == null) {
        expect(frame, isNull, reason: reason);
        continue;
      }
      expect(frame, isNotNull, reason: reason);
      expect(frame!.frameIndex, c['frameIdx'], reason: reason);
      expect(frame.sheetIndex, c['sheet'], reason: reason);
      expect(frame.col, c['col'], reason: reason);
      expect(frame.row, c['row'], reason: reason);
      expect(frame.x, c['x'], reason: reason);
      expect(frame.y, c['y'], reason: reason);
      expect(frame.width, c['w'], reason: reason);
      expect(frame.height, c['h'], reason: reason);
    }
  });

  test('danmaku selection matches the cross-language golden vectors', () {
    for (final raw in vectors['danmakuSelection'] as List<dynamic>) {
      final c = raw as Map<String, dynamic>;
      final payload = <String, List<Danmaku>>{};
      (c['payload'] as Map<String, dynamic>).forEach((key, value) {
        payload[key] = (value as List<dynamic>)
            .map((item) => Danmaku.fromJson(
                  Map<String, dynamic>.from(item as Map),
                ))
            .toList(growable: false);
      });
      final selection = selectDanmaku(
        payload,
        episodeNumber: c['episodeNumber'] as int,
        allowLegacyKeyFallback: c['allowLegacyKeyFallback'] as bool? ?? false,
      );
      final expected = c['expected'] as Map<String, dynamic>;
      final reason = 'danmaku selection mismatch for ${c['name']}';
      expect(selection.key, expected['key'], reason: reason);
      expect(
        selection.usedLegacyFallback,
        expected['usedLegacyFallback'],
        reason: reason,
      );
      final expectedItems =
          (expected['items'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(
        selection.items.map((danmaku) => danmaku.text).toList(),
        expectedItems.map((item) => item['text']).toList(),
        reason: reason,
      );
      expect(
        selection.items.map((danmaku) => danmaku.time).toList(),
        expectedItems.map((item) => (item['time'] as num).toDouble()).toList(),
        reason: reason,
      );
    }
  });

  test('v2 response envelope decrypts to the golden plaintext', () async {
    final response = vectors['responseDecrypt'] as Map<String, dynamic>;
    final fnk2 = vectors['fnk2'] as Map<String, dynamic>;
    final code = Fnk2Code.tryParse(fnk2['code'] as String)!;
    final signKey = await code.deriveSignKey();
    final keyx = decodeBase64UrlNoPadding(response['keyxBase64Url'] as String);
    final plaintext = await decryptResponseEnvelope(
      payloadBase64Url: response['payloadBase64Url'] as String,
      signKey: signKey,
      keyx: keyx,
    );
    expect(plaintext, response['plaintext']);
  });
}
