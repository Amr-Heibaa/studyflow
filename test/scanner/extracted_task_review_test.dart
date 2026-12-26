import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/features/scanner/presentation/screens/extracted_task_review_screen.dart';
import 'package:studyflow/features/tasks/data/task_repository.dart';
import 'package:studyflow/features/tasks/data/task_repository_failure.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';

const _complete =
    'TEST-101 Mobile Application Development\n'
    'Assignment 2: Firebase Login Screen\n'
    'Deadline: 15/12/2026 11:59 PM\n'
    'Submit on Moodle.';

final _now = DateTime.utc(2026, 12, 12, 10);

final _title = find.byKey(const Key('reviewTitleField'));
final _course = find.byKey(const Key('reviewCourseField'));
final _description = find.byKey(const Key('reviewDescriptionField'));
final _estimate = find.byKey(const Key('reviewEstimateField'));
final _date = find.byKey(const Key('reviewDateButton'));
final _time = find.byKey(const Key('reviewTimeButton'));
final _reviewed = find.byKey(const Key('reviewConfirmedCheckbox'));
final _save = find.byKey(const Key('reviewSaveButton'));
final _discard = find.byKey(const Key('reviewDiscardButton'));
final _saveError = find.byKey(const Key('reviewSaveError'));

Finder _typeChip(AcademicTaskType type) =>
    find.byKey(Key('reviewType_${type.name}'));
Finder _priorityChip(AcademicTaskPriority value) =>
    find.byKey(Key('reviewPriority_${value.name}'));

/// Shared task store with scripted failures before or after the write.
class _TaskRepository implements TaskRepository {
  final stored = <String, AcademicTask>{};
  final adds = <AcademicTask>[];
  final updates = <AcademicTask>[];

  /// Taken one per write: the failure, and whether the write still landed.
  final failures = <({TaskRepositoryError code, bool stored})>[];
  Completer<void>? pending;

  Future<void> _write(AcademicTask task) async {
    await pending?.future;
    final failure = failures.isEmpty ? null : failures.removeAt(0);
    if (failure == null || failure.stored) stored[task.id] = task;
    if (failure != null) throw TaskRepositoryFailure(failure.code);
  }

  @override
  Future<void> add(AcademicTask task) async {
    adds.add(task);
    if (stored.containsKey(task.id)) {
      throw const TaskRepositoryFailure(TaskRepositoryError.alreadyExists);
    }
    await _write(task);
  }

  @override
  Future<void> update(AcademicTask task) async {
    updates.add(task);
    await _write(task);
  }

  @override
  Stream<List<AcademicTask>> watchTasks({bool includeDeleted = false}) =>
      Stream.value(stored.values.toList());

  @override
  Future<void> delete(String taskId) => throw UnimplementedError();

  @override
  Future<void> complete(String taskId) => throw UnimplementedError();
}

class _Uid extends Notifier<String?> {
  @override
  String? build() => 'student-1';
  void set(String? uid) => state = uid;
}

final _uid = NotifierProvider<_Uid, String?>(_Uid.new);

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  late _TaskRepository tasks;
  late List<Course> courses;
  late String timeZone;
  bool? result;
  var closed = false;

  setUp(() {
    tasks = _TaskRepository();
    courses = [buildCourse()];
    timeZone = 'Africa/Cairo';
    result = null;
    closed = false;
  });

  Future<ProviderContainer> open(
    WidgetTester tester,
    String text, {
    Brightness brightness = Brightness.light,
    double textScale = 1,
    Size size = const Size(400, 900),
    Stream<List<Course>>? courseStream,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var ids = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUidProvider.overrideWith((ref) => ref.watch(_uid)),
          courseRepositoryProvider.overrideWithValue(
            FakeCourseRepository(now: () => _now),
          ),
          coursesOf.overrideWith(
            (ref, _) => courseStream ?? Stream.value(courses),
          ),
          studentRepositoryProvider.overrideWithValue(
            FakeStudentRepository(
              seed: buildStudentProfile().copyWith(timeZone: timeZone),
            ),
          ),
          taskRepositoryProvider.overrideWithValue(tasks),
          taskClockProvider.overrideWithValue(FixedClock(_now)),
          taskIdGeneratorProvider.overrideWithValue(() => 'scan-${++ids}'),
        ],
        child: MaterialApp(
          theme: brightness == Brightness.light
              ? AppTheme.light()
              : AppTheme.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) =>
                          ExtractedTaskReviewScreen(recognizedText: text),
                    ),
                  );
                  closed = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    if (courseStream == null) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
    return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.pumpAndSettle(); // Let a focused field finish scrolling.
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> provide(WidgetTester tester, {bool confirm = true}) async {
    await tester.enterText(_estimate, '90');
    await tap(tester, _priorityChip(AcademicTaskPriority.high));
    if (confirm) await tap(tester, _reviewed);
  }

  String text(WidgetTester tester, Finder field) =>
      tester.widget<TextField>(field).controller!.text;
  bool selected(WidgetTester tester, Finder chip) =>
      tester.widget<ChoiceChip>(chip).selected;
  Finder labelOf(Finder button, String label) =>
      find.descendant(of: button, matching: find.text(label));

  testWidgets('shows the parsed values and saves nothing by itself', (
    tester,
  ) async {
    await open(tester, _complete);

    expect(find.text('Review extracted task'), findsOneWidget);
    expect(text(tester, _title), 'Assignment 2: Firebase Login Screen');
    expect(text(tester, _description), 'Submit on Moodle.');
    expect(
      find.descendant(
        of: _course,
        matching: find.text('TEST-101 · Mobile Application Development'),
      ),
      findsOneWidget,
    );
    expect(selected(tester, _typeChip(AcademicTaskType.assignment)), isTrue);
    expect(labelOf(_date, 'Tue, Dec 15'), findsNothing);
    expect(labelOf(_date, 'Dec 15, 2026'), findsOneWidget);
    expect(labelOf(_time, '11:59 PM'), findsOneWidget);
    expect(find.text('Detected'), findsNWidgets(6));
    // Never inferred.
    expect(text(tester, _estimate), isEmpty);
    for (final priority in AcademicTaskPriority.values) {
      expect(selected(tester, _priorityChip(priority)), isFalse);
    }
    expect(find.text('You provide'), findsNWidgets(2));
    expect(tasks.adds, isEmpty);
  });

  testWidgets('shows progress until the courses are loaded', (tester) async {
    final stream = StreamController<List<Course>>();
    addTearDown(stream.close);
    await open(tester, _complete, courseStream: stream.stream);
    expect(find.text('Reading the announcement…'), findsOneWidget);

    stream.add(courses);
    await tester.pumpAndSettle();
    expect(text(tester, _title), 'Assignment 2: Firebase Login Screen');

    // Later course changes keep the student's edits.
    await tester.enterText(_title, 'My title');
    stream.addError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(text(tester, _title), 'My title');
    stream.add(const []);
    await tester.pumpAndSettle();
    expect(text(tester, _title), 'My title');
    await tap(tester, _save);
    expect(find.text('Choose an active course.'), findsOneWidget);
  });

  testWidgets('saves the reviewed values once with source ocr', (tester) async {
    await open(tester, _complete);
    await tester.enterText(_title, 'Assignment 2: Login');
    await tester.enterText(_description, '');
    await tap(tester, _typeChip(AcademicTaskType.project));
    await provide(tester);
    await tap(tester, _save);

    final task = tasks.stored.values.single;
    expect(task.id, 'scan-1');
    expect(task.source, AcademicTaskSource.ocr);
    expect(task.title, 'Assignment 2: Login');
    expect(task.description, isNull);
    expect(task.type, AcademicTaskType.project);
    expect(task.courseId, 'course-1');
    expect(task.deadline, DateTime.utc(2026, 12, 15, 21, 59));
    expect(task.priority, AcademicTaskPriority.high);
    expect(task.estimatedMinutes, 90);
    expect(task.remainingMinutes, 90);
    expect(task.status, AcademicTaskStatus.pending);
    expect(tasks.adds, hasLength(1));
    expect(closed, isTrue);
    expect(result, isTrue);
  });

  testWidgets('requires duration, priority and the review check', (
    tester,
  ) async {
    await open(tester, _complete);
    await tap(tester, _save);

    expect(find.text('Enter a positive number of minutes.'), findsOneWidget);
    expect(find.text('Choose a priority.'), findsOneWidget);
    expect(
      find.text('Confirm that you have reviewed the details.'),
      findsOneWidget,
    );
    expect(tasks.adds, isEmpty);

    await provide(tester, confirm: false);
    await tap(tester, _save);
    expect(find.text('Choose a priority.'), findsNothing);
    expect(tasks.adds, isEmpty, reason: 'not confirmed yet');

    await tap(tester, _reviewed);
    await tap(tester, _save);
    expect(tasks.adds, hasLength(1));
  });

  testWidgets('missing fields stay empty, are marked and block saving', (
    tester,
  ) async {
    await open(tester, 'Please bring your student card.');

    expect(text(tester, _title), isEmpty);
    expect(labelOf(_date, 'Choose date'), findsOneWidget);
    expect(labelOf(_time, 'Choose time'), findsOneWidget);
    expect(find.text('Not found'), findsNWidgets(5));

    await provide(tester);
    await tap(tester, _save);
    expect(find.text('Task title is required.'), findsOneWidget);
    expect(find.text('Choose an active course.'), findsOneWidget);
    expect(find.text('Choose the task type.'), findsOneWidget);
    expect(find.text('Choose the deadline date and time.'), findsOneWidget);
    expect(tasks.adds, isEmpty);

    await tester.enterText(_title, 'Student card');
    await tap(tester, _course);
    await tester.tap(
      find.text('TEST-101 · Mobile Application Development').last,
    );
    await tester.pumpAndSettle();
    await tap(tester, _typeChip(AcademicTaskType.other));
    await tap(tester, _date);
    await tester.tap(find.text('20'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tap(tester, _time);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Added by you'), findsNWidgets(7));
    await tap(tester, _save);

    expect(tasks.stored.values.single.deadline, DateTime.utc(2026, 12, 20, 15));
  });

  testWidgets('a date without a time never gets a default time', (
    tester,
  ) async {
    await open(tester, 'TEST-101 Quiz 1 due 17 Dec 2026');
    expect(labelOf(_date, 'Dec 17, 2026'), findsOneWidget);
    expect(labelOf(_time, 'Choose time'), findsOneWidget);
    await provide(tester);
    await tap(tester, _save);
    expect(find.text('Choose the deadline date and time.'), findsOneWidget);
    expect(tasks.adds, isEmpty);
  });

  testWidgets('an ambiguous course needs an explicit choice', (tester) async {
    courses = [
      buildCourse(),
      buildCourse(id: 'course-2').copyWith(code: 'TEST-102'),
    ];
    await open(
      tester,
      'Mobile Application Development\nQuiz 1 due 17 Dec 2026 17:00',
    );
    expect(find.text('Unclear'), findsOneWidget);
    expect(
      find.text(
        'The text matches several courses: '
        'TEST-101 · Mobile Application Development, '
        'TEST-102 · Mobile Application Development.',
      ),
      findsOneWidget,
    );
    await provide(tester);
    await tap(tester, _save);
    expect(tasks.adds, isEmpty);

    await tap(tester, _course);
    await tester.tap(
      find.text('TEST-102 · Mobile Application Development').last,
    );
    await tester.pumpAndSettle();
    await tap(tester, _save);
    expect(tasks.stored.values.single.courseId, 'course-2');
  });

  testWidgets('an unknown course code is named, not created', (tester) async {
    await open(tester, 'MATH210 Linear Algebra\nQuiz 1');
    expect(
      find.text('MATH210 is not one of your courses. Choose a course.'),
      findsOneWidget,
    );
  });

  testWidgets('a student without courses is told what to do', (tester) async {
    courses = const [];
    await open(tester, _complete);
    expect(find.textContaining('Add one in the Courses tab'), findsOneWidget);
  });

  testWidgets('an ambiguous and an invalid date are explained', (tester) async {
    await open(tester, 'TEST-101 Quiz 1 due 05/06/2026 17:00');
    expect(labelOf(_date, 'Choose date'), findsOneWidget);
    expect(find.text('Unclear'), findsOneWidget);
    await tap(tester, _discard);
    await tester.tap(find.text('Discard').last);
    await tester.pumpAndSettle();

    await open(tester, 'TEST-101 Quiz 1 due 31/02/2026 17:00');
    expect(find.text('Invalid'), findsOneWidget);
    expect(find.textContaining('does not exist'), findsOneWidget);
  });

  testWidgets('clock-change times are rejected until corrected', (
    tester,
  ) async {
    timeZone = 'America/New_York';
    for (final (deadline, message) in [
      ('14 March 2027 2:30 AM', 'This time does not exist'),
      ('1 November 2026 1:30 AM', 'This time occurs twice'),
    ]) {
      await open(tester, 'TEST-101 Quiz 1 due $deadline');
      expect(find.textContaining(message), findsOneWidget, reason: deadline);
      await provide(tester);
      await tap(tester, _save);
      expect(tasks.adds, isEmpty, reason: deadline);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a passed deadline is pointed out but allowed', (tester) async {
    await open(tester, 'TEST-101 Quiz 1 due 1 Dec 2026 17:00');
    expect(
      find.textContaining('This deadline has already passed.'),
      findsOneWidget,
    );
    await provide(tester);
    await tap(tester, _save);
    expect(tasks.adds, hasLength(1));
  });

  testWidgets('several tasks must be resolved to one', (tester) async {
    await open(
      tester,
      'TEST-101\nAssignment 1: Sorting due 14 Dec 2026 17:00\n'
      'Quiz 2: Trees on 16 Dec 2026 10:00 AM',
    );
    expect(find.byKey(const Key('reviewMultipleTasks')), findsOneWidget);
    expect(text(tester, _title), isEmpty);
    expect(labelOf(_date, 'Choose date'), findsOneWidget);
    await provide(tester);
    await tap(tester, _save);
    expect(tasks.adds, isEmpty);

    await tap(tester, find.byKey(const Key('reviewTaskChoice1')));
    expect(text(tester, _title), 'Quiz 2: Trees');
    expect(selected(tester, _typeChip(AcademicTaskType.quiz)), isTrue);
    expect(labelOf(_date, 'Choose date'), findsOneWidget);
    await tap(tester, _save);
    expect(tasks.adds, isEmpty, reason: 'its deadline is still open');
  });

  group('exactly once', () {
    testWidgets('repeated taps start one save and leaving is blocked', (
      tester,
    ) async {
      tasks.pending = Completer();
      await open(tester, _complete);
      await provide(tester);
      final button = tester.widget<FilledButton>(_save);
      button.onPressed!();
      button.onPressed!();
      await tester.pump();
      expect(find.text('Saving…'), findsOneWidget);
      expect(tester.widget<FilledButton>(_save).onPressed, isNull);
      expect(tester.widget<TextField>(_title).enabled, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Discard this scan?'), findsNothing);
      expect(closed, isFalse);

      tasks.pending!.complete();
      await tester.pumpAndSettle();
      expect(tasks.adds, hasLength(1));
      expect(result, isTrue);
    });

    testWidgets('a failed save keeps the edits and reuses the task ID', (
      tester,
    ) async {
      tasks.failures.add((
        code: TaskRepositoryError.unavailable,
        stored: false,
      ));
      await open(tester, _complete);
      await tester.enterText(_title, 'Edited');
      await provide(tester);
      await tap(tester, _save);

      expect(closed, isFalse);
      expect(_saveError, findsOneWidget);
      expect(find.textContaining('will not create a second task'), findsOne);
      expect(text(tester, _title), 'Edited');
      expect(text(tester, _estimate), '90');

      await tap(tester, _save);
      expect(tasks.adds.map((task) => task.id), ['scan-1', 'scan-1']);
      expect(tasks.stored, hasLength(1));
      expect(result, isTrue);
    });

    testWidgets('an unconfirmed write that landed is not written again', (
      tester,
    ) async {
      tasks.failures.add((code: TaskRepositoryError.unavailable, stored: true));
      await open(tester, _complete);
      await provide(tester);
      await tap(tester, _save);
      expect(closed, isFalse);
      await tap(tester, _save);

      expect(tasks.stored, hasLength(1));
      expect(tasks.updates, isEmpty);
      expect(result, isTrue);
    });

    testWidgets('edits after an unconfirmed write reach the same task', (
      tester,
    ) async {
      tasks.failures.add((code: TaskRepositoryError.unknown, stored: true));
      await open(tester, _complete);
      await provide(tester);
      await tap(tester, _save);
      await tester.enterText(_title, 'Second thoughts');
      await tap(tester, _save);

      expect(tasks.stored.keys, ['scan-1']);
      expect(tasks.stored['scan-1']!.title, 'Second thoughts');
      expect(tasks.stored['scan-1']!.source, AcademicTaskSource.ocr);
      expect(result, isTrue);
    });

    testWidgets('a rejected save says why and is not a success', (
      tester,
    ) async {
      tasks.failures.add((
        code: TaskRepositoryError.inactiveCourse,
        stored: false,
      ));
      await open(tester, _complete);
      await provide(tester);
      await tap(tester, _save);
      expect(
        find.text('Choose an active course before saving this task.'),
        findsOneWidget,
      );
      expect(closed, isFalse);
    });

    testWidgets('a definite failure after an unconfirmed one is named', (
      tester,
    ) async {
      tasks.failures
        ..add((code: TaskRepositoryError.unavailable, stored: false))
        ..add((code: TaskRepositoryError.inactiveCourse, stored: false));
      await open(tester, _complete);
      await provide(tester);
      await tap(tester, _save);
      await tap(tester, _save);
      expect(
        find.text('Choose an active course before saving this task.'),
        findsOneWidget,
      );
      expect(closed, isFalse);
    });

    testWidgets('an ID used by another task is never treated as saved', (
      tester,
    ) async {
      final other = buildAcademicTask(id: 'scan-1');
      tasks.stored['scan-1'] = other;
      await open(tester, _complete);
      await provide(tester);
      await tap(tester, _save);
      expect(tasks.stored['scan-1'], other);
      expect(_saveError, findsOneWidget);
      expect(closed, isFalse);
    });
  });

  group('cancel', () {
    testWidgets('discarding asks first and saves nothing', (tester) async {
      await open(tester, _complete);
      await tester.enterText(_title, 'Edited');
      await tap(tester, _discard);
      expect(find.text('Discard this scan?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(text(tester, _title), 'Edited');

      await tap(tester, _discard);
      await tester.tap(find.text('Discard').last);
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(result, isNot(true));
      expect(tasks.adds, isEmpty);
    });

    testWidgets('Android back asks too', (tester) async {
      await open(tester, _complete);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard this scan?'), findsOneWidget);
      expect(closed, isFalse);
    });

    testWidgets(
      'after an unconfirmed save it does not claim nothing was saved',
      (tester) async {
        tasks.failures.add((
          code: TaskRepositoryError.unavailable,
          stored: true,
        ));
        await open(tester, _complete);
        await provide(tester);
        await tap(tester, _save);
        await tap(tester, _discard);
        expect(find.textContaining('Nothing has been saved'), findsNothing);
        expect(find.textContaining('may already be in Tasks'), findsOneWidget);
      },
    );
  });

  group('another account', () {
    testWidgets('closes the draft without saving it', (tester) async {
      final container = await open(tester, _complete);
      await tap(tester, _date);
      expect(find.byType(DatePickerDialog), findsOneWidget);
      container.read(_uid.notifier).set('student-2');
      await tester.pumpAndSettle();

      expect(find.byType(ExtractedTaskReviewScreen), findsNothing);
      expect(find.byType(DatePickerDialog), findsNothing);
      expect(find.textContaining('Firebase Login'), findsNothing);
      expect(result, isNot(true));
      expect(tasks.adds, isEmpty);
    });

    testWidgets('a save still running is not reported to the new account', (
      tester,
    ) async {
      tasks.pending = Completer();
      final container = await open(tester, _complete);
      await provide(tester);
      await tester.tap(_save);
      await tester.pump();
      container.read(_uid.notifier).set(null);
      await tester.pumpAndSettle();
      tasks.pending!.complete();
      await tester.pumpAndSettle();
      expect(result, isNot(true));
      expect(tasks.adds, hasLength(1));
    });
  });

  for (final brightness in Brightness.values) {
    for (final (name, size, scale) in [
      ('phone', const Size(400, 900), 1.0),
      ('small phone, large text', const Size(320, 568), 2.0),
    ]) {
      testWidgets('fits ${brightness.name} $name and stays accessible', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await open(
          tester,
          'Mobile Application Development\nQuiz 1\nAssignment 2\n05/06/2026',
          brightness: brightness,
          size: size,
          textScale: scale,
        );
        // The keyboard leaves little room; the focused field stays reachable.
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
        await tester.pumpAndSettle();
        await tester.ensureVisible(_estimate);
        await tester.enterText(_estimate, '45');
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        await tap(tester, _save);
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    }
  }
}
