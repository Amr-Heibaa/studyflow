import '../../../models/local_date.dart';
import 'parsed_announcement.dart';

typedef ParsedDeadline = ({
  ParsedField<LocalDate> date,
  ParsedField<int> minuteOfDay,
});

const _month =
    '(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|'
    'aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)';
const _weekday =
    '(?:mon(?:day)?|tue(?:s(?:day)?)?|wed(?:nesday)?|thu(?:rs?(?:day)?)?|'
    'fri(?:day)?|sat(?:urday)?|sun(?:day)?)';
const _relative =
    '(?:today|tonight|tomorrow|(?:next|this|coming) (?:week|month|$_weekday)\\b|'
    'end of (?:the |this |next )?(?:week|month|day)|in \\d+ (?:days?|weeks?))';

/// Start of a date, weekday, relative date or time inside a sentence.
const deadlineStart =
    '(?:$_weekday\\b[ ,]|$_weekday\$|$_relative|'
    '\\d{1,2}(?:st|nd|rd|th)? (?:of )?$_month\\b|$_month\\.? \\d|'
    '\\d{1,4}[/.-]\\d{1,2}[/.-]\\d|\\d{1,2}/\\d|\\d{1,2} ?: ?\\d\\d|'
    '\\d{1,2} ?[ap]\\.?m\\b)';

final monthOrWeekday = RegExp('^(?:$_month|$_weekday)\$', caseSensitive: false);

bool startsWithDate(String text) =>
    RegExp('^$deadlineStart', caseSensitive: false).hasMatch(text);

/// Whether [text] says that it is about a date or a deadline.
bool hasDeadlineWords(String text) => RegExp(
  '\\b(?:due|deadline)\\b|\\b$deadlineStart',
  caseSensitive: false,
).hasMatch(text);

/// Wording that makes a date the task's deadline (or the day of a quiz/exam).
final _cue = RegExp(
  r'\b(?:due|deadline|submit(?:ted)?|submission|deliver(?:ed)?|hand(?:ed)? in|'
  r'no later than|before|by|held|scheduled|takes? place|will be|date|on|'
  r'quiz|exam|examination|midterm|mid-term|final|test|assignment|project)\b',
  caseSensitive: false,
);

/// Dates about something else.
final _otherDate = RegExp(
  r'\b(?:posted|published|announced|issued|released|updated|dated|created|'
  r'starts?|opens?|available from)\b[^.\n]*$',
  caseSensitive: false,
);
final _deadlineWord = RegExp(
  r'\b(?:due|deadline|submit(?:ted)?|submission)\b',
  caseSensitive: false,
);

// Dates with a full year may be broken over two lines by OCR.
final _dayMonthYear = RegExp(
  '(?<![\\d/.-])(\\d{1,2})(?:st|nd|rd|th)?( |\\n)(?:of )?($_month)\\b\\.?,?'
  '\\s(\\d{4})(?!\\d)',
  caseSensitive: false,
);
final _monthDayYear = RegExp(
  '\\b($_month)\\b\\.? (\\d{1,2})(?:st|nd|rd|th)?(?:, ?|\\s)(\\d{4})(?!\\d)',
  caseSensitive: false,
);
final _isoDate = RegExp(
  r'(?<![\d/.-])(\d{4}) ?([-/.]) ?(\d{1,2}) ?\2 ?(\d{1,2})(?![\d/])',
);
final _numericDate = RegExp(
  r'(?<![\d/.-])(\d{1,2}) ?([-/.]) ?(\d{1,2}) ?\2 ?(\d{4}|\d{2})(?![\d/])',
);

/// Date-like text that cannot be read without guessing: no year, or OCR
/// letters among the digits.
final _unclearDates = [
  RegExp('\\b[\\dOoIl]{1,2}(?:st|nd|rd|th)? $_month\\b', caseSensitive: false),
  RegExp('\\b$_month\\b\\.? [\\dOoIl]{1,4}\\b', caseSensitive: false),
  RegExp(
    r'\b(?=[\dOoIl]*\d|[OoIl]+[/.-][\dOoIl]*\d)[\dOoIl]{1,4}/[\dOoIl]{1,2}'
    r'(?:/[\dOoIl]{2,4})?\b',
  ),
  RegExp(
    r'\b(?=\S*[OoIl])(?=\S*\d)[\dOoIl]{1,4}([.-])[\dOoIl]{1,2}\1[\dOoIl]{2,4}\b',
  ),
  RegExp('\\b$_relative', caseSensitive: false),
  RegExp(
    '\\b(?:on|by|due|before|until|next|this) $_weekday\\b',
    caseSensitive: false,
  ),
];

final _time = RegExp(
  r'(?<![\d:/.])(\d{1,2})(?: ?: ?(\d{2})|\.(\d{2})(?= ?[ap]\.?m))?'
  r'(?: ?([ap])\.? ?m\b\.?)?(?![\d:])',
  caseSensitive: false,
);
final _noon = RegExp(r'\b(?:12 )?noon\b', caseSensitive: false);
final _unclearTime = RegExp(
  r'\bmidnight\b|\bend of (?:the )?day\b|'
  r'\b(?=[\dOoIl]*[OoIl])[\dOoIl]{1,2}:[\dOoIlS]{2}|\b\d{1,2}:(?=\d?[OoIlS])\w{2}',
  caseSensitive: false,
);

final class _DateMention {
  const _DateMention(this.start, this.end, this.field);

  final int start;
  final int end;
  final ParsedField<LocalDate> field;
}

/// Reads the deadline from normalized text.
///
/// One clearly labelled date and time, or an issue. A missing year, unknown
/// day/month order, AM/PM or a second date is never resolved by guessing.
ParsedDeadline parseDeadline(String source) {
  final mentions = _dateMentions(source);
  var masked = source;
  for (final mention in mentions) {
    masked = masked.replaceRange(
      mention.start,
      mention.end,
      '#' * (mention.end - mention.start),
    );
  }

  final relevant = <_DateMention>[];
  for (final mention in mentions) {
    final before = _sentenceBefore(source, mention.start);
    if (_otherDate.hasMatch(before) && !_deadlineWord.hasMatch(before)) {
      continue;
    }
    relevant.add(mention);
  }

  _DateMention? used;
  ParsedField<LocalDate> date;
  if (relevant.isEmpty) {
    date = _unclearDates.any((pattern) => pattern.hasMatch(masked))
        ? const ParsedField.ambiguous()
        : const ParsedField.missing();
  } else {
    final values = {for (final mention in relevant) mention.field.value};
    final unclear = _unclearDates
        .take(4) // Relative wording next to a full date only repeats it.
        .any((pattern) => pattern.hasMatch(masked));
    final first = relevant.first;
    if (values.length > 1 || unclear) {
      date = const ParsedField.ambiguous();
    } else if (first.field.value != null &&
        !relevant.any((mention) => _hasCue(source, mention.start))) {
      date = const ParsedField.ambiguous();
    } else {
      date = first.field;
      used = first;
    }
  }
  return (date: date, minuteOfDay: _parseTime(source, masked, used));
}

/// Whether nothing remains of [text] besides deadline wording.
bool isOnlyDeadline(String text) {
  if (!hasDeadlineWords(text)) return false;
  var rest = text;
  for (final mention in _dateMentions(text).reversed) {
    rest = rest.replaceRange(mention.start, mention.end, ' ');
  }
  for (final pattern in [..._unclearDates, _noon, _unclearTime, _time]) {
    rest = rest.replaceAll(pattern, ' ');
  }
  rest = rest.replaceAll(
    RegExp(
      '\\b(?:submission|final|due|deadline|date|time|is|on|at|by|before|the|'
      'to|from|and|or|of|$_weekday)\\b',
      caseSensitive: false,
    ),
    ' ',
  );
  return !RegExp('[A-Za-z]{2}').hasMatch(rest);
}

List<_DateMention> _dateMentions(String source) {
  final mentions = <_DateMention>[];
  void add(RegExpMatch match, ParsedField<LocalDate> field) {
    if (mentions.any((m) => m.start < match.end && match.start < m.end)) {
      return;
    }
    mentions.add(
      _DateMention(match.start, match.end, _checked(source, match, field)),
    );
  }

  for (final m in _isoDate.allMatches(source)) {
    add(m, _date(m[1]!, m[3]!, m[4]!));
  }
  for (final m in _dayMonthYear.allMatches(source)) {
    // "Quiz 3⏎December 2026" does not say the 3rd of December.
    if (m[2] == '\n' &&
        !RegExp(
          '(?:\\b(?:on|by|due|before|day|$_weekday),? ?|[:,] ?|^|\\n)\$',
          caseSensitive: false,
        ).hasMatch(source.substring(0, m.start))) {
      continue;
    }
    add(m, _date(m[4]!, '${_monthNumber(m[3]!)}', m[1]!));
  }
  for (final m in _monthDayYear.allMatches(source)) {
    add(m, _date(m[3]!, '${_monthNumber(m[1]!)}', m[2]!));
  }
  for (final m in _numericDate.allMatches(source)) {
    final first = int.parse(m[1]!);
    final second = int.parse(m[3]!);
    if (m[4]!.length == 2) {
      add(m, const ParsedField.ambiguous());
    } else if (first != second && first <= 12 && second <= 12) {
      add(m, const ParsedField.ambiguous());
    } else if (second > 12 && first <= 12) {
      add(m, _date(m[4]!, m[1]!, m[3]!));
    } else {
      add(m, _date(m[4]!, m[3]!, m[1]!));
    }
  }
  return mentions..sort((a, b) => a.start.compareTo(b.start));
}

/// Rejects a date that is one end of a range or contradicts its weekday.
ParsedField<LocalDate> _checked(
  String source,
  RegExpMatch match,
  ParsedField<LocalDate> field,
) {
  final value = field.value;
  if (value == null) return field;
  final before = source.substring(0, match.start);
  if (RegExp(r'\d(?:st|nd|rd|th)? ?(?:-|to|and|or|&|/) ?$').hasMatch(before)) {
    return const ParsedField.ambiguous();
  }
  final weekday = RegExp(
    '\\b($_weekday),?\\s?(?:the )?\$',
    caseSensitive: false,
  ).firstMatch(before)?[1];
  const names = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  if (weekday != null &&
      names.indexOf(weekday.substring(0, 3).toLowerCase()) + 1 !=
          value.isoWeekday) {
    return const ParsedField.ambiguous();
  }
  return field;
}

ParsedField<LocalDate> _date(String year, String month, String day) {
  final y = int.parse(year);
  final m = int.parse(month);
  final d = int.parse(day);
  if (y < 2000 || y > 2099 || LocalDate.validateFields(y, m, d).isNotEmpty) {
    return const ParsedField.invalid();
  }
  return ParsedField.found(LocalDate(y, m, d));
}

int _monthNumber(String name) =>
    const [
      'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
      'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
    ].indexOf(name.substring(0, 3).toLowerCase()) +
    1;

/// The current sentence up to [offset]; the previous line when it is empty.
String _sentenceBefore(String source, int offset) {
  final before = source.substring(0, offset);
  final line = before.lastIndexOf('\n') + 1;
  var sentence = before.substring(line);
  final stop = sentence.lastIndexOf(RegExp(r'[.;!?] (?=[A-Z])'));
  if (stop >= 0) sentence = sentence.substring(stop + 1);
  final isStart = RegExp(
    '^(?:$_weekday,? ?)?\$',
    caseSensitive: false,
  ).hasMatch(sentence.trim());
  if (!isStart || line == 0) return sentence;
  final previous = before.substring(0, line - 1);
  return previous.substring(previous.lastIndexOf('\n') + 1);
}

bool _hasCue(String source, int offset) =>
    _cue.hasMatch(_sentenceBefore(source, offset));

ParsedField<int> _parseTime(String source, String masked, _DateMention? date) {
  final values = <int>{};
  var unclear = false;
  var invalid = false;
  var elsewhere = false;

  var offset = 0;
  for (final line in masked.split('\n')) {
    final lineStart = offset;
    offset += line.length + 1;
    var sentenceStart = lineStart;
    for (final sentence in line.split(RegExp(r'(?<=[.;!?]) (?=[A-Z])'))) {
      final start = sentenceStart;
      sentenceStart += sentence.length + 1;
      final isDeadline =
          (date != null &&
              date.start < start + sentence.length &&
              start < date.end) ||
          _deadlineWord.hasMatch(sentence) ||
          RegExp(
            '^(?:(?:deadline |due )?time ?:|at |by |before |'
            '\\d{1,2}(?: ?: ?\\d\\d)? ?(?:[ap]\\.?m\\.?)?\$|'
            '\\d{1,2} ?: ?\\d\\d)',
            caseSensitive: false,
          ).hasMatch(sentence);

      void add(ParsedField<int> field) {
        if (!isDeadline) {
          elsewhere = true;
        } else if (field.value case final value?) {
          values.add(value);
        } else if (field.issue == FieldIssue.invalid) {
          invalid = true;
        } else {
          unclear = true;
        }
      }

      if (_unclearTime.hasMatch(sentence)) add(const ParsedField.ambiguous());
      if (_noon.hasMatch(sentence)) add(const ParsedField.found(12 * 60));
      for (final match in _time.allMatches(sentence)) {
        final minutes = match[2] ?? match[3];
        final half = match[4]?.toLowerCase();
        if (minutes == null && half == null) continue; // A plain number.
        add(
          _minuteOfDay(int.parse(match[1]!), int.parse(minutes ?? '0'), half),
        );
      }
    }
  }

  if (values.length > 1 || unclear || (values.isNotEmpty && invalid)) {
    return const ParsedField.ambiguous();
  }
  if (invalid) return const ParsedField.invalid();
  if (values.isNotEmpty) return ParsedField.found(values.single);
  return elsewhere
      ? const ParsedField.ambiguous()
      : const ParsedField.missing();
}

ParsedField<int> _minuteOfDay(int hour, int minute, String? half) {
  if (minute > 59 || hour > 23 || (half != null && (hour < 1 || hour > 12))) {
    return const ParsedField.invalid();
  }
  if (half != null) {
    return ParsedField.found(
      (hour % 12 + (half == 'p' ? 12 : 0)) * 60 + minute,
    );
  }
  // "5:00" may be morning or evening.
  if (hour >= 1 && hour <= 12) return const ParsedField.ambiguous();
  return ParsedField.found(hour * 60 + minute);
}
