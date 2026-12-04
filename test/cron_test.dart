import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

void main() {
  group('CronExpression', () {
    test('parses six- and seven-field expressions', () {
      final six = CronExpression.parse('0 0 3 * * ?');
      expect(six.fields, hasLength(6));
      expect(six.hasYear, isFalse);
      expect(six.year, isNull);
      expect(six.second.value, 0);
      expect(six.minute.value, 0);
      expect(six.hour.value, 3);

      final seven = CronExpression.parse('0 0 0 1 1 ? 2027');
      expect(seven.fields, hasLength(7));
      expect(seven.hasYear, isTrue);
      expect(seven.year!.value, 2027);
    });

    test('accepts Quartz special characters per field', () {
      expect(CronExpression.isValid('0 0 0 L * ?'), isTrue);
      expect(CronExpression.isValid('0 0 0 15W * ?'), isTrue);
      expect(CronExpression.isValid('0 0 0 ? * 2#1'), isTrue);
      expect(CronExpression.isValid('0 0 0 ? * 6L'), isTrue);
      expect(CronExpression.isValid('0 0/30 9-17 * * ?'), isTrue);
      expect(CronExpression.isValid('*/5 * * * * ?'), isTrue);
      expect(CronExpression.isValid('0 0,15,30 * * * ?'), isTrue);
    });

    test('rejects out-of-range values and wrong shapes', () {
      expect(CronExpression.isValid(''), isFalse);
      expect(CronExpression.isValid('   '), isFalse);
      expect(CronExpression.isValid('not a cron'), isFalse);
      expect(CronExpression.isValid('0 0'), isFalse);
      expect(CronExpression.isValid('0 61 * * * ?'), isFalse);
      expect(CronExpression.isValid('0 0 24 * * ?'), isFalse);
      expect(CronExpression.isValid('0 0 0 32 * ?'), isFalse);
      expect(CronExpression.isValid('0 0 0 ? * 8'), isFalse);
      expect(CronExpression.isValid('0 0 0 ? * 2#6'), isFalse);
      expect(CronExpression.isValid('0 0 0 ? * 2#0'), isFalse);
      expect(CronExpression.isValid('0 0 0 ? * 2#1 1999'), isFalse);
      expect(CronExpression.isValid('0 0 */0 * * ?'), isFalse);
      expect(CronExpression.isValid('0 0 5-3 * * ?'), isFalse);
      expect(CronExpression.isValid('0 0 0 L ? *'), isFalse);
      expect(CronExpression.isValid('0 0 0 ? * L'), isFalse);
    });

    test('enforces day-of-month / day-of-week mutual exclusion', () {
      expect(CronExpression.isValid('0 0 3 * * ?'), isTrue);
      expect(CronExpression.isValid('0 0 3 ? * 2'), isTrue);
      expect(CronExpression.isValid('0 0 3 * * *'), isFalse);
      expect(CronExpression.isValid('0 0 3 ? * ?'), isFalse);
      final check = CronValidation.check('0 0 3 * * *');
      expect(check.valid, isFalse);
      expect(check.reason, contains('exactly one of'));
    });

    test('tryParse returns null while parse throws with field detail', () {
      expect(CronExpression.tryParse('0 61 * * * ?'), isNull);
      expect(
        () => CronExpression.parse('0 61 * * * ?'),
        throwsA(isA<CronFormatException>()),
      );
      try {
        CronExpression.parse('0 61 * * * ?');
        fail('expected CronFormatException');
      } on CronFormatException catch (e) {
        expect(e.field, isNull);
        expect(e.expression, '0 61 * * * ?');
        expect(e.message, 'invalid minute field "61"');
      }
    });
  });

  group('describeCronExpression', () {
    test('describes common shapes in Chinese', () {
      expect(describeCronExpression('0 0 3 * * ?'), '每天 03:00');
      expect(describeCronExpression('0/10 * * * * ?'), '每 10 秒');
      expect(describeCronExpression('0 0/20 * * * ?'), '每 20 分钟');
      expect(describeCronExpression('0 0 0/3 * * ?'), '每 3 小时');
      expect(describeCronExpression('0 0 18 ? * 2'), '每周周一 18:00');
      expect(describeCronExpression('0 0 9 1 * ?'), '每月 1 号 09:00');
      expect(describeCronExpression('0 0 9 1,15 * ?'), '每月 1、15 号 09:00');
    });

    test('returns null for uncovered shapes and invalid input', () {
      // The client summary covers only the shapes listed above; `*/N`,
      // `#`/`L` and ranges fall back to showing the raw expression.
      expect(describeCronExpression('*/10 * * * * ?'), isNull);
      expect(describeCronExpression('0 0 */3 * * ?'), isNull);
      expect(describeCronExpression('0 0 0 ? * 2#1'), isNull);
      expect(describeCronExpression('0 0 0 ? * 6L'), isNull);
      expect(describeCronExpression('0 0/30 9-17 * * ?'), isNull);
      expect(describeCronExpression('0 0 0 1 1 ? 2027'), isNull);
      expect(describeCronExpression('not a cron'), isNull);
    });

    test('validation result carries the description when available', () {
      final check = CronValidation.check('0 0 3 * * ?');
      expect(check.valid, isTrue);
      expect(check.description, '每天 03:00');
      expect(check.expression, isNotNull);
    });
  });
}
