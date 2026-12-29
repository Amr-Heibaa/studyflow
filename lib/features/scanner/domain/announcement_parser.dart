import 'dart:math' as math;

import '../../../models/academic_enums.dart';
import '../../../models/course.dart';
import 'deadline_parser.dart';
import 'parsed_announcement.dart';

export 'parsed_announcement.dart';

/// Turns the scanned text into one task.
ParsedAnnouncement parseAnnouncement(
  String text, {
  Iterable<Course> courses = const [],
}) {
  final source = _normalize(text);
  final course = _matchCourse(source, courses);
  final sentences = _split(source, course.spans);
  final deadline = parseDeadline(source);

  final headings = <_Heading>[];
  for (final sentence in sentences) {
    for (final heading in _headingsIn(sentence)) {
      final known = headings.indexWhere(heading.isSameTaskAs);
      if (known < 0) headings.add(heading);
    }
  }
  final tasks = headings.where((heading) => heading.standsAlone).toList();
  if (tasks.length > 1) {
    return ParsedAnnouncement(
      title: const ParsedField.ambiguous(),
      courseId: course.field,
      type: const ParsedField.ambiguous(),
      date: const ParsedField.ambiguous(),
      minuteOfDay: const ParsedField.ambiguous(),
      description: const ParsedField.missing(),
      unknownCourseCode: course.unknownCode,
      taskChoices: [
        for (final task in tasks) (title: task.title, type: task.type),
      ],
    );
  }

  final titled = _findTitle(sentences, tasks.firstOrNull);
  return ParsedAnnouncement(
    title: titled == null
        ? const ParsedField.missing()
        : ParsedField.found(titled.title),
    courseId: course.field,
    type: _findType(sentences, titled),
    date: deadline.date,
    minuteOfDay: deadline.minuteOfDay,
    description: _findDescription(sentences, titled?.sentence),
    unknownCourseCode: course.unknownCode,
  );
}

/// Cleans up the scanned text.
String _normalize(String text) {
  final lines = text
      .replaceAll(RegExp(r'\r\n?'), '\n')
      .replaceAll(RegExp('[\u2010-\u2015\u2212]'), '-')
      .replaceAll(RegExp('[\u2018\u2019]'), "'")
      .replaceAll(RegExp('[\u201C\u201D]'), '"')
      .replaceAll('\uFF1A', ':')
      .split('\n')
      .map(
        (line) => line
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim()
            .replaceFirst(RegExp('^[\u2022\u25CF\u25AA\u00B7*] ?'), '')
            .replaceAllMapped(RegExp(r'(\w) :(?= |$)'), (m) => '${m[1]}:'),
      )
      .where((line) => line.isNotEmpty);
  return lines.join('\n');
}

typedef _Span = ({int start, int end});
typedef _CourseResult = ({
  ParsedField<String> field,
  String? unknownCode,
  List<_Span> spans,
});

final _courseCode = RegExp(
  r'(?<![A-Za-z0-9])[A-Z]{2,4}[ -]?\d{3}(?![A-Za-z0-9])',
);

const _besideCourseName = {
  'course', 'subject', 'module', 'in', 'for', 'the', 'of', 'on', 'dear', //
  'assignment', 'homework', 'quiz', 'exam', 'midterm', 'final', 'project',
  'lab', 'revision', 'reminder', 'deadline', 'due', 'students', 'class',
  'announcement', 'task', 'title', 'type', 'sheet', 'report', 'milestone',
};

/// Finds the course in the text.
_CourseResult _matchCourse(String source, Iterable<Course> courses) {
  final byCode = <String>{};
  final byName = <String>{};
  final weak = <String>{};
  final codeSpans = <_Span>[];
  final names = <({String id, _Span span})>[];

  for (final course in courses) {
    if (course.isArchived) continue;
    final code = course.code?.replaceAll(RegExp(r'[\s-]'), '') ?? '';
    if (code.isNotEmpty) {
      final pattern = code.split('').map(RegExp.escape).join('[ -]?');
      for (final match in RegExp(
        '(?<![A-Za-z0-9])$pattern(?![A-Za-z0-9])',
        caseSensitive: false,
      ).allMatches(source)) {
        byCode.add(course.id);
        codeSpans.add((start: match.start, end: match.end));
      }
    }
    final name = course.name
        .trim()
        .split(RegExp(r'\s+'))
        .map(RegExp.escape)
        .join(r'\s+');
    for (final match in RegExp(
      '(?<![A-Za-z0-9])$name(?![A-Za-z0-9])',
      caseSensitive: false,
    ).allMatches(source)) {
      final first = source[match.start];
      if (first == first.toLowerCase() && first != first.toUpperCase()) {
        continue;
      }
      names.add((id: course.id, span: (start: match.start, end: match.end)));
    }
  }

  final nameSpans = <_Span>[];
  for (final name in names) {
    final insideLonger = names.any(
      (other) =>
          other.span.start <= name.span.start &&
          other.span.end >= name.span.end &&
          other.span.end - other.span.start > name.span.end - name.span.start,
    );
    if (insideLonger) continue;
    if (_isPartOfLongerName(source, name.span)) {
      weak.add(name.id);
    } else {
      byName.add(name.id);
      nameSpans.add(name.span);
    }
  }

  String? unknownCode;
  final unknownSpans = <_Span>[];
  for (final match in _courseCode.allMatches(source)) {
    if (codeSpans.any((s) => s.start < match.end && match.start < s.end)) {
      continue;
    }
    if (match.start > 0 && source[match.start - 1] != '\n') continue;
    unknownCode ??= match[0];
    unknownSpans.add((start: match.start, end: match.end));
  }

  final strong = {...byCode, ...byName};
  final ParsedField<String> field;
  if (strong.length == 1 && (byCode.isNotEmpty || unknownCode == null)) {
    field = ParsedField.found(strong.single);
  } else if (strong.isNotEmpty || weak.isNotEmpty) {
    field = ParsedField.ambiguous(List.unmodifiable({...strong, ...weak}));
  } else {
    field = const ParsedField.missing();
  }
  return (
    field: field,
    unknownCode: byCode.isEmpty ? unknownCode : null,
    spans: [...codeSpans, ...nameSpans, ...unknownSpans],
  );
}

/// Checks if the name belongs to a different course.
bool _isPartOfLongerName(String source, _Span span) {
  bool extendsName(String word) =>
      word[0] == word[0].toUpperCase() &&
      word[0] != word[0].toLowerCase() &&
      !_besideCourseName.contains(word.toLowerCase()) &&
      !RegExp(r'\d').hasMatch(word);
  final before = RegExp(r"([A-Za-z0-9&']+) $")
      .firstMatch(source.substring(0, span.start))
      ?.group(1);
  if (before != null && extendsName(before) && !_isMonthOrDay(before)) {
    return true;
  }
  final after = source.substring(span.end);
  if (RegExp(r'^ (?:\d|I{1,3}|IV|V)(?![\w/:.-])').hasMatch(after) &&
      !startsWithDate(after.substring(1))) {
    return true;
  }
  final next = RegExp(r"^ (?:& |and )?([A-Za-z0-9']+)").firstMatch(after)?[1];
  return next != null && extendsName(next) && !_isMonthOrDay(next);
}

/// Checks if a word is a month or a day.
bool _isMonthOrDay(String word) => monthOrWeekday.hasMatch(word);

/// One sentence of the text.
final class _Sentence {
  const _Sentence(this.text, {required this.line, required this.isCourse});

  final String text;
  final int line;

  final bool isCourse;
}

final _sentenceEnd = RegExp(r'(?<=[A-Za-z0-9)][.;!?]) (?=[A-Z])');

/// Splits the text into sentences.
List<_Sentence> _split(String source, List<_Span> courseSpans) {
  final sentences = <_Sentence>[];
  var offset = 0;
  var line = 0;
  var wrapped = 0;
  for (final text in source.split('\n')) {
    var start = wrapped;
    var found = start < text.length;
    while (found) {
      found = false;
      final lead = RegExp(
        r'^(?:(?:course|subject|module):)?[ ,:()|-]*',
        caseSensitive: false,
      ).firstMatch(text.substring(start))!;
      for (final span in courseSpans) {
        if (span.start == offset + start + lead.end) {
          start = span.end - offset;
          found = start < text.length;
        }
      }
    }
    wrapped = math.max(0, start - text.length - 1);
    var rest = text.substring(start.clamp(0, text.length));
    if (start > 0) rest = rest.replaceFirst(RegExp(r'^[ ,:.()|-]+'), '');
    final hadCourse = start > 0;
    if (rest.isEmpty) {
      sentences.add(_Sentence(text, line: line, isCourse: true));
    } else {
      final parts = rest.split(_sentenceEnd);
      for (final (index, part) in parts.indexed) {
        final isName =
            index == 0 &&
            hadCourse &&
            _headingAt(part) == null &&
            !hasDeadlineWords(part);
        sentences.add(_Sentence(part, line: line, isCourse: isName));
      }
    }
    offset += text.length + 1;
    line++;
  }
  return sentences;
}

const _types = <String, AcademicTaskType>{
  r'assignments?|homeworks?|hw|lab reports?|problem sets?':
      AcademicTaskType.assignment,
  r'quiz(?:zes)?': AcademicTaskType.quiz,
  r'(?:mid-?term|final) (?:exam(?:ination)?|test)|exam(?:ination)?s?|mid-?terms?|tests?':
      AcademicTaskType.exam,
  r'project milestones?|projects?|milestones?': AcademicTaskType.project,
  r'revision|revise': AcademicTaskType.revision,
};

const _untyped = 'labs?|presentations?|exercises?|essays?|worksheets?|reports?';

final _typePatterns = {
  for (final MapEntry(:key, :value) in _types.entries)
    RegExp('\\b(?:$key)\\b', caseSensitive: false): value,
};
final _reading = RegExp(
  r'\bread(?:ing)?\b.*\b(?:chapters?|pages?|sections?|ch\.?|pp?\.) ?\d',
  caseSensitive: false,
);

const _qualifiers =
    'final|first|second|third|weekly|online|short|pop|group|team|individual|'
    'graded|course|term|programming|practical|written|oral|take-home|bonus';

final _heading = RegExp(
  '\\b((?:(?:$_qualifiers) )*)(${_types.keys.join('|')}|$_untyped)\\b'
  r'(?: ?(?:no\.?|number|#)? ?(\d{1,2})(?![\d/:.-]*\d))?',
  caseSensitive: false,
);

final _leadIn = RegExp(
  r"^(?:(?:reminder|note|important|attention|announcement|notice|task|title)"
  r"[:!-]+ ?|dear (?:all|students),? ?|(?:please|kindly) |(?:be )?note(?:d)? that |(?:students|you) must |"
  r"(?:submit|upload|complete|prepare for|hand in) |(?:the|your|a|an|our) |"
  r"(?:- |\d{1,2}[.)] ))+",
  caseSensitive: false,
);

final _titleEnd = RegExp(
  r'[,;(]? ?\b(?:will|is|are|was|has|have|must|should|due|deadline|covers?|'
  r'covering|before|by|starts?|takes place|postponed|moved|extended|changed|results?|scheduled|to be|submission|'
  r'(?:in|at) (?:hall|room|lab|class)|(?:on|at|for) (?='
  '$deadlineStart))|'
  r'[,;(]? ?\b(?='
  '$deadlineStart)|[(]| - (?=due)',
  caseSensitive: false,
);

final _questionTopic = RegExp(
  r': (?:what|how|why|when|where|which|who)\b',
  caseSensitive: false,
);
final _verb = RegExp(
  r'^ ?(?:is|are|was|has|have|will|must|should)$',
  caseSensitive: false,
);

/// A task heading such as "Assignment 2".
final class _Heading {
  _Heading({
    required this.sentence,
    required this.title,
    required this.word,
    required this.type,
    required this.number,
    required this.standsAlone,
  });

  final _Sentence sentence;
  final String title;
  final String word;
  final AcademicTaskType? type;
  final int? number;

  final bool standsAlone;

  /// Checks if two headings mean the same task.
  bool isSameTaskAs(_Heading other) {
    if (type != other.type || (type == null && word != other.word)) {
      return false;
    }
    if (number != null && other.number != null) return number == other.number;
    if (number == null && other.number == null) {
      final mid = RegExp('mid');
      final last = RegExp('final');
      final a = title.toLowerCase();
      final b = other.title.toLowerCase();
      if ((mid.hasMatch(a) && last.hasMatch(b)) ||
          (last.hasMatch(a) && mid.hasMatch(b))) {
        return false;
      }
      if (a.contains(': ') && b.contains(': ')) return a == b;
    }
    return true;
  }
}

/// Finds the heading at the start of a text.
RegExpMatch? _headingAt(String text) {
  final rest = text.replaceFirst(_leadIn, '');
  final match = _heading.firstMatch(rest);
  return match != null && match.start == 0 ? match : null;
}

/// Finds all headings in a sentence.
List<_Heading> _headingsIn(_Sentence sentence) {
  if (sentence.isCourse || _label.hasMatch(sentence.text)) return const [];
  final rest = sentence.text.replaceFirst(_leadIn, '');
  final first = _headingAt(sentence.text);
  if (first == null) return const [];
  final title = _cutTitle(rest);
  final colon = title.indexOf(':');

  final joined = <RegExpMatch>[first];
  for (final match in _heading.allMatches(colon < 0 ? title : '')) {
    if (match.start == 0) continue;
    final between = title.substring(joined.last.end, match.start);
    if (RegExp(r'^ ?(?:and|&|,|\+|, and) ?(?:the )?$').hasMatch(between)) {
      joined.add(match);
    }
  }
  return [
    for (final match in joined)
      _Heading(
        sentence: sentence,
        title: joined.length > 1 ? match[0]!.trim() : title,
        word: match[2]!.toLowerCase(),
        type: _typeOf(match[0]!),
        number: int.tryParse(match[3] ?? ''),
        standsAlone:
            match[3] != null ||
            joined.length > 1 ||
            colon == first.end ||
            hasDeadlineWords(sentence.text),
      ),
  ];
}

typedef _Title = ({String title, AcademicTaskType? type, _Sentence sentence});

final _titleLabel = RegExp(
  r'^(?:task|title)(?: title)?: ?',
  caseSensitive: false,
);

/// Finds the task title.
_Title? _findTitle(List<_Sentence> sentences, _Heading? heading) {
  for (final sentence in sentences) {
    if (!_titleLabel.hasMatch(sentence.text)) continue;
    final title = _cutTitle(sentence.text.replaceFirst(_titleLabel, ''));
    if (title.isNotEmpty) {
      return (title: title, type: _typeOf(title), sentence: sentence);
    }
  }
  if (heading != null) {
    return (
      title: heading.title,
      type: heading.type,
      sentence: heading.sentence,
    );
  }
  for (final sentence in sentences) {
    final headings = _headingsIn(sentence);
    if (headings.isEmpty || _isInstruction(sentence.text)) continue;
    final found = headings.first;
    return (title: found.title, type: found.type, sentence: sentence);
  }
  for (final sentence in sentences) {
    if (sentence.isCourse || _label.hasMatch(sentence.text)) continue;
    final request = RegExp(
      r'^(?:please|kindly|reminder[:!-])',
      caseSensitive: false,
    ).hasMatch(sentence.text);
    final rest = sentence.text.replaceFirst(_leadIn, '');
    final match = _heading.firstMatch(rest);
    final type = _typeOf(rest);
    if ((request || rest.startsWith(RegExp('[Rr]ead '))) &&
        match?[3] == null &&
        type != null &&
        !_isInstruction(sentence.text)) {
      final title = _cutTitle(
        rest
            .replaceAll(RegExp(r'\b(?:your|the) ', caseSensitive: false), '')
            .replaceFirst(RegExp(r' of \d+ \w+'), ''),
      );
      return (title: title, type: type, sentence: sentence);
    }
    if (match == null || (match[3] == null && _isInstruction(sentence.text))) {
      continue;
    }
    if (match[3] == null && !hasDeadlineWords(sentence.text)) continue;
    return (
      title: _cutTitle(rest.substring(match.start)),
      type: _typeOf(match[0]!),
      sentence: sentence,
    );
  }
  return null;
}

/// Checks if the text only says how to submit.
bool _isInstruction(String text) => RegExp(
  r'^(?:please |kindly )?(?:submit|upload|hand in|send|email)\b|'
  r'\b(?:files?|must be|should be)\b',
  caseSensitive: false,
).hasMatch(text);

/// Removes extra words from the title.
String _cutTitle(String text) {
  var title = text.replaceFirst(
    RegExp(r' (?:next|this) (?:week|month)(?= on )', caseSensitive: false),
    '',
  );
  final isQuestion = _questionTopic.hasMatch(title);
  final end = _titleEnd
      .allMatches(title)
      .where((m) => m.start > 0 && !(isQuestion && _verb.hasMatch(m[0]!)))
      .firstOrNull;
  if (end != null) title = title.substring(0, end.start);
  title = title.replaceFirst(RegExp(r'[\s.,;:(-]+$'), '').trim();
  return title.isEmpty ? '' : title[0].toUpperCase() + title.substring(1);
}

/// Finds the task type in a text.
AcademicTaskType? _typeOf(String text) {
  AcademicTaskType? type;
  int? start;
  for (final MapEntry(key: pattern, value: candidate)
      in _typePatterns.entries) {
    final match = pattern.firstMatch(text);
    if (match != null && (start == null || match.start < start)) {
      start = match.start;
      type = candidate;
    }
  }
  return type ?? (_reading.hasMatch(text) ? AcademicTaskType.revision : null);
}

final _typeLabel = RegExp(r'^(?:task )?type: ?', caseSensitive: false);

/// Finds the type of the task.
ParsedField<AcademicTaskType> _findType(
  List<_Sentence> sentences,
  _Title? title,
) {
  for (final sentence in sentences) {
    if (!_typeLabel.hasMatch(sentence.text)) continue;
    final type = _typeOf(sentence.text.replaceFirst(_typeLabel, ''));
    if (type != null) return ParsedField.found(type);
  }
  final fromTitle = title?.type;
  if (fromTitle != null) return ParsedField.found(fromTitle);
  final mentioned = {
    for (final sentence in sentences)
      if (!sentence.isCourse) ?_typeOf(sentence.text),
  };
  return mentioned.isEmpty
      ? const ParsedField.missing()
      : ParsedField.ambiguous(List.unmodifiable(mentioned));
}

final _label = RegExp(
  r'^(?:(?:submission |final )?(?:deadline|date|time|due)(?: date| time)?|'
  r'(?:task )?type|posted|published|course|subject|module)\b ?:',
  caseSensitive: false,
);
final _descriptionLabel = RegExp(
  r'^(?:description|instructions?|details|notes?|requirements): ?',
  caseSensitive: false,
);

/// Collects the rest as the description.
ParsedField<String> _findDescription(
  List<_Sentence> sentences,
  _Sentence? titleSentence,
) {
  final buffer = StringBuffer();
  int? line;
  for (final sentence in sentences) {
    if (identical(sentence, titleSentence) ||
        sentence.isCourse ||
        _label.hasMatch(sentence.text) ||
        isOnlyDeadline(sentence.text)) {
      continue;
    }
    final text = sentence.text.replaceFirst(_descriptionLabel, '');
    if (!RegExp('[A-Za-z]{2}').hasMatch(text)) continue;
    if (line != null) buffer.write(line == sentence.line ? ' ' : '\n');
    buffer.write(text);
    line = sentence.line;
  }
  return buffer.isEmpty
      ? const ParsedField.missing()
      : ParsedField.found(buffer.toString());
}
