/// Local validation and human-readable description of Quartz-dialect cron
/// expressions used by the thumbnail scan scheduler.
///
/// The rules mirror the expressions the FlyNarwhal client generator emits:
/// six or seven fields (second minute hour day-of-month month day-of-week
/// [year]), with `?`, `L`, `W` and `#` special characters. Validation is pure
/// local computation; use `analysis.previewThumbnailCron` to ask the server
/// for upcoming fire times.
library;

/// Thrown by [CronExpression.parse] when an expression is not a valid
/// Quartz-dialect cron expression.
class CronFormatException implements Exception {
  const CronFormatException(this.message, {this.expression, this.field})
      : super();

  /// A user-presentable reason, in English.
  final String message;
  final String? expression;

  /// Zero-based field index (0 = seconds), when the error is field-specific.
  final int? field;

  @override
  String toString() => 'CronFormatException: $message';
}

/// Which of the six or seven cron fields a [CronField] describes, carrying
/// the inclusive value bounds of that field.
enum CronFieldKind {
  second(0, 59),
  minute(0, 59),
  hour(0, 23),
  dayOfMonth(1, 31),
  month(1, 12),
  dayOfWeek(1, 7),
  year(2000, 3000);

  const CronFieldKind(this.minValue, this.maxValue);

  final int minValue;
  final int maxValue;

  /// English label used in validation messages.
  String get label => switch (this) {
        CronFieldKind.second => 'second',
        CronFieldKind.minute => 'minute',
        CronFieldKind.hour => 'hour',
        CronFieldKind.dayOfMonth => 'day-of-month',
        CronFieldKind.month => 'month',
        CronFieldKind.dayOfWeek => 'day-of-week',
        CronFieldKind.year => 'year',
      };
}

/// A single validated field of a [CronExpression].
class CronField {
  const CronField({
    required this.kind,
    required this.value,
    required this.source,
  });

  final CronFieldKind kind;

  /// Normalized numeric value, when the field names a single value.
  final int? value;

  /// The trimmed field text as it appeared in the expression.
  final String source;

  @override
  String toString() => source;
}

/// A parsed and validated Quartz cron expression.
///
/// Use [parse] (throws) or [tryParse] (returns null) to build one, and
/// [describe] for a Chinese human-readable summary of common schedules.
class CronExpression {
  CronExpression._(this.expression, this.fields);

  /// The trimmed source expression.
  final String expression;

  /// Six fields, or seven when a year is present.
  final List<CronField> fields;

  bool get hasYear => fields.length == 7;

  CronField get second => fields[0];
  CronField get minute => fields[1];
  CronField get hour => fields[2];
  CronField get dayOfMonth => fields[3];
  CronField get month => fields[4];
  CronField get dayOfWeek => fields[5];
  CronField? get year => hasYear ? fields[6] : null;

  /// Parse [expression], throwing [CronFormatException] when invalid.
  factory CronExpression.parse(String expression) {
    final parsed = tryParse(expression);
    if (parsed == null) {
      throw CronFormatException(_lastError ?? 'invalid cron expression',
          expression: expression.trim());
    }
    return parsed;
  }

  /// Parse [expression], returning null when invalid.
  static CronExpression? tryParse(String expression) {
    _lastError = null;
    final trimmed = expression.trim();
    if (trimmed.isEmpty) {
      _lastError = 'cron expression is required';
      return null;
    }
    final tokens = trimmed.split(RegExp(r'\s+'));
    if (tokens.length != 6 && tokens.length != 7) {
      _lastError = 'expected 6 or 7 fields, found ${tokens.length}';
      return null;
    }
    final kinds = <CronFieldKind>[
      CronFieldKind.second,
      CronFieldKind.minute,
      CronFieldKind.hour,
      CronFieldKind.dayOfMonth,
      CronFieldKind.month,
      CronFieldKind.dayOfWeek,
      if (tokens.length == 7) CronFieldKind.year,
    ];
    final fields = <CronField>[];
    for (var i = 0; i < kinds.length; i++) {
      final field = _parseField(kinds[i], tokens[i]);
      if (field == null) {
        _lastError =
            'invalid ${kinds[i].label} field "${tokens[i]}"';
        return null;
      }
      fields.add(field);
    }
    // Quartz requires exactly one of day-of-month / day-of-week to be `?`.
    final dayUnspecified = fields[3].source == '?';
    final weekUnspecified = fields[5].source == '?';
    if (dayUnspecified == weekUnspecified) {
      _lastError = 'exactly one of day-of-month and day-of-week must be "?"';
      return null;
    }
    return CronExpression._(trimmed, List.unmodifiable(fields));
  }

  /// True when [expression] is a valid Quartz cron expression.
  static bool isValid(String expression) => tryParse(expression) != null;

  /// Chinese human-readable summary, or null for shapes not covered.
  ///
  /// The summary matches the client dialog wording. Callers can fall back to
  /// showing [expression] itself when this returns null.
  String? describe() => describeCronExpression(expression);

  static String? _lastError;

  static final RegExp _rangePattern = RegExp(r'^(\d+)-(\d+)$');
  static final RegExp _incrementPattern = RegExp(r'^(\d+)/(\d+)$');
  static final RegExp _starIncrementPattern = RegExp(r'^\*/(\d+)$');
  static final RegExp _listPattern = RegExp(r'^\d+(,\d+)*$');
  static final RegExp _nearestWeekdayPattern = RegExp(r'^(\d+)W$');
  static final RegExp _nthWeekdayPattern = RegExp(r'^(\d+)#(\d+)$');
  static final RegExp _lastWeekdayPattern = RegExp(r'^(\d+)L$');

  static CronField? _parseField(CronFieldKind kind, String token) {
    bool inRange(int v) => v >= kind.minValue && v <= kind.maxValue;

    CronField field([int? value]) =>
        CronField(kind: kind, value: value, source: token);

    final single = RegExp(r'^\d+$').firstMatch(token);
    if (single != null) {
      final value = int.parse(token);
      return inRange(value) ? field(value) : null;
    }
    if (token == '*') return field();
    if (token == '?') {
      if (kind == CronFieldKind.dayOfMonth ||
          kind == CronFieldKind.dayOfWeek ||
          kind == CronFieldKind.year) {
        return field();
      }
      return null;
    }
    if (token == 'L' && kind == CronFieldKind.dayOfMonth) return field();

    final nearestWeekday = _nearestWeekdayPattern.firstMatch(token);
    if (nearestWeekday != null && kind == CronFieldKind.dayOfMonth) {
      final day = int.parse(nearestWeekday.group(1)!);
      return inRange(day) ? field() : null;
    }
    final nthWeekday = _nthWeekdayPattern.firstMatch(token);
    if (nthWeekday != null && kind == CronFieldKind.dayOfWeek) {
      final weekday = int.parse(nthWeekday.group(1)!);
      final nth = int.parse(nthWeekday.group(2)!);
      if (!inRange(weekday) || nth < 1 || nth > 5) return null;
      return field();
    }
    final lastWeekday = _lastWeekdayPattern.firstMatch(token);
    if (lastWeekday != null && kind == CronFieldKind.dayOfWeek) {
      final weekday = int.parse(lastWeekday.group(1)!);
      return inRange(weekday) ? field() : null;
    }
    final range = _rangePattern.firstMatch(token);
    if (range != null) {
      final lo = int.parse(range.group(1)!);
      final hi = int.parse(range.group(2)!);
      return inRange(lo) && inRange(hi) && lo < hi ? field() : null;
    }
    final increment = _incrementPattern.firstMatch(token);
    if (increment != null) {
      final start = int.parse(increment.group(1)!);
      final step = int.parse(increment.group(2)!);
      return inRange(start) && step >= 1 ? field() : null;
    }
    final starIncrement = _starIncrementPattern.firstMatch(token);
    if (starIncrement != null) {
      final step = int.parse(starIncrement.group(1)!);
      return step >= 1 ? field() : null;
    }
    if (_listPattern.hasMatch(token)) {
      final values = token.split(',').map(int.parse).toSet();
      if (values.any((v) => !inRange(v))) return null;
      return field();
    }
    return null;
  }

  @override
  String toString() => expression;
}

/// Validate [expression] and return a user-presentable result.
///
/// Unlike [CronExpression.parse], this never throws. `reason` is populated
/// only when `valid` is false. `description` is a Chinese summary when the
/// schedule matches a common shape.
class CronValidation {
  const CronValidation({
    required this.valid,
    this.reason,
    this.description,
    this.expression,
  });

  final bool valid;
  final String? reason;
  final String? description;
  final CronExpression? expression;

  factory CronValidation.check(String expression) {
    final parsed = CronExpression.tryParse(expression);
    if (parsed == null) {
      return CronValidation(
        valid: false,
        reason: CronExpression._lastError ?? 'invalid cron expression',
      );
    }
    return CronValidation(
      valid: true,
      description: parsed.describe(),
      expression: parsed,
    );
  }
}

/// Human-readable Chinese summary of a cron expression, or null when the
/// expression is valid but uses a shape the summary does not cover.
String? describeCronExpression(String expression) {
  final parsed = CronExpression.tryParse(expression);
  if (parsed == null) return null;
  final t = parsed.expression.split(RegExp(r'\s+'));
  final second = t[0];
  final minute = t[1];
  final hour = t[2];
  final day = t[3];
  final month = t[4];
  final week = t[5];
  if (month != '*') return null;

  int? single(String token) =>
      RegExp(r'^\d+$').hasMatch(token) ? int.tryParse(token) : null;

  final stepMinute = RegExp(r'^(\d+)/(\d+)$').firstMatch(minute);
  final stepHour = RegExp(r'^(\d+)/(\d+)$').firstMatch(hour);
  final stepSecond = RegExp(r'^(\d+)/(\d+)$').firstMatch(second);
  if (stepSecond != null &&
      minute == '*' &&
      hour == '*' &&
      day == '*' &&
      week == '?') {
    return '每 ${stepSecond.group(2)} 秒';
  }
  if (stepMinute != null && hour == '*' && day == '*' && week == '?') {
    return '每 ${stepMinute.group(2)} 分钟';
  }
  if (stepHour != null &&
      single(minute) != null &&
      day == '*' &&
      week == '?') {
    return '每 ${stepHour.group(2)} 小时';
  }

  final m = single(minute);
  final h = single(hour);
  if (second != '0' || m == null || h == null) return null;
  final time = '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

  if ((day == '*' || day == '?') && (week == '?' || week == '*')) {
    return '每天 $time';
  }
  if (day == '?' && week != '?' && week != '*') {
    final days = _expandNumericList(week, 1, 7);
    if (days != null && days.isNotEmpty) {
      const names = <String>[
        '周日',
        '周一',
        '周二',
        '周三',
        '周四',
        '周五',
        '周六',
      ];
      return '每周${days.map((d) => names[d - 1]).join('、')} $time';
    }
  }
  if (week == '?' && day != '*' && day != '?') {
    final days = _expandNumericList(day, 1, 31);
    if (days != null && days.isNotEmpty) {
      return '每月 ${days.join('、')} 号 $time';
    }
  }
  return null;
}

List<int>? _expandNumericList(String token, int min, int max) {
  final values = <int>[];
  for (final part in token.split(',')) {
    final range = RegExp(r'^(\d+)-(\d+)$').firstMatch(part);
    if (range != null) {
      final lo = int.parse(range.group(1)!);
      final hi = int.parse(range.group(2)!);
      if (lo < min || hi > max || lo > hi) return null;
      values.addAll(List.generate(hi - lo + 1, (i) => lo + i));
      continue;
    }
    final value = int.tryParse(part);
    if (value == null || value < min || value > max) return null;
    values.add(value);
  }
  return values..sort();
}
