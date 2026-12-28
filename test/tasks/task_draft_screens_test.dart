// SFP-62: the Drafts screen, from the Tasks screen, on a real SQLite database.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/services/local_database.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/core/widgets/widgets.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/features/tasks/data/sqlite_task_draft_repository.dart';
import 'package:studyflow/features/tasks/data/task_draft_failure.dart';
import 'package:studyflow/features/tasks/data/task_draft_repository.dart';
import 'package:studyflow/features/tasks/domain/task_draft.dart';
import 'package:studyflow/features/tasks/presentation/screens/task_draft_form_screen.dart';
import 'package:studyflow/features/tasks/presentation/screens/task_drafts_screen.dart';
import 'package:studyflow/features/tasks/presentation/screens/tasks_screen.dart';
import 'package:studyflow/features/tasks/providers/task_draft_providers.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';

import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';
import 'task_draft_test_support.dart';

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  testWidgets('a student creates, views, edits and deletes a draft', (
    tester,
  ) async {
    final stored = _RealTimeDrafts(memoryDatabase());
    Future<List<TaskDraft>> list() async =>
        (await tester.runAsync(stored.list))!;
    await _pumpTasks(tester, stored);

    // From Tasks to an empty list.
    await tester.tap(find.byTooltip('Drafts'));
    await _settle(tester);
    expect(find.byType(TaskDraftsScreen), findsOneWidget);
    expect(find.text('No drafts yet'), findsOneWidget);

    // Create: the title is required, the notes are not.
    await tester.tap(find.byTooltip('Add draft'));
    await _settle(tester);
    await tester.enterText(_title, '   ');
    await tester.tap(_save);
    await _settle(tester);
    expect(find.text('Draft title is required.'), findsOneWidget);
    expect(await list(), isEmpty);

    await tester.enterText(_title, 'Read chapter 4');
    await tester.tap(_save);
    await _settle(tester);
    expect(find.byType(TaskDraftFormScreen), findsNothing);
    expect(find.text('Draft saved.'), findsOneWidget);
    expect(find.text('Read chapter 4'), findsOneWidget);
    expect((await list()).single.notes, isNull);

    // Edit: the form opens with the stored text.
    await tester.tap(find.text('Read chapter 4'));
    await _settle(tester);
    expect(find.text('Edit draft'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Read chapter 4'), findsOneWidget);
    await tester.enterText(_title, 'Read chapter 5');
    await tester.enterText(_notes, 'Before the quiz');
    await tester.tap(_save);
    await _settle(tester);
    expect(find.text('Read chapter 4'), findsNothing);
    expect(find.text('Read chapter 5'), findsOneWidget);
    expect(find.text('Before the quiz'), findsOneWidget);
    expect(await list(), hasLength(1));

    // Delete: only after the confirmation.
    await tester.tap(find.byTooltip('Delete draft Read chapter 5'));
    await _settle(tester);
    await tester.tap(find.text('Cancel'));
    await _settle(tester);
    expect(find.text('Read chapter 5'), findsOneWidget);
    expect(await list(), hasLength(1));

    await tester.tap(find.byTooltip('Delete draft Read chapter 5'));
    await _settle(tester);
    expect(find.byType(ConfirmDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await _settle(tester);
    expect(find.text('No drafts yet'), findsOneWidget);
    expect(await list(), isEmpty);
  });

  testWidgets('drafts open and work while the profile cannot be read', (
    tester,
  ) async {
    await _pumpTasks(tester, _RealTimeDrafts(memoryDatabase()), online: false);
    expect(find.byType(ErrorView), findsOneWidget);
    await tester.tap(find.byTooltip('Drafts'));
    await _settle(tester);
    await _create(tester, 'Offline idea');
    expect(find.text('Offline idea'), findsOneWidget);
  });

  testWidgets('shows loading, then an error, and a retry reads again', (
    tester,
  ) async {
    final drafts = FakeTaskDraftRepository()..reads = Completer();
    await _pumpDrafts(tester, drafts);
    expect(find.byType(LoadingView), findsOneWidget);

    drafts.reads!.completeError(const TaskDraftFailure(TaskDraftError.storage));
    await tester.pumpAndSettle();
    expect(find.byType(ErrorView), findsOneWidget);
    expect(find.textContaining('storage of this phone'), findsOneWidget);

    drafts.reads = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No drafts yet'), findsOneWidget);
  });

  testWidgets('a failed save keeps the typed text and can be repeated', (
    tester,
  ) async {
    final drafts = FakeTaskDraftRepository()..failWrites = true;
    await _pumpDrafts(tester, drafts);
    await _create(tester, 'Keep me');
    expect(find.byType(TaskDraftFormScreen), findsOneWidget);
    expect(find.textContaining('storage of this phone'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Keep me'), findsOneWidget);

    drafts.failWrites = false;
    await tester.tap(_save);
    await tester.pumpAndSettle();
    expect(find.byType(TaskDraftFormScreen), findsNothing);
    expect(drafts.stored.single.title, 'Keep me');
  });

  for (final fails in [false, true]) {
    testWidgets('Back during a save leaves only the form and reports a '
        '${fails ? 'failed' : 'finished'} save', (tester) async {
      final drafts = FakeTaskDraftRepository()
        ..writeGate = Completer()
        ..failWrites = fails;
      await _pumpDrafts(tester, drafts, pushed: true);
      await tester.tap(find.byTooltip('Add draft'));
      await tester.pumpAndSettle();
      await tester.enterText(_title, 'Slow phone');
      await tester.tap(_save);
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      drafts.writeGate!.complete(); // While the form is still sliding away.
      await tester.pumpAndSettle();

      expect(find.byType(TaskDraftFormScreen), findsNothing);
      expect(find.byType(TaskDraftsScreen), findsOneWidget);
      expect(find.text('Slow phone'), fails ? findsNothing : findsOneWidget);
      expect(
        find.textContaining(fails ? 'storage of this phone' : 'Draft saved.'),
        findsOneWidget,
      );
    });
  }

  testWidgets('a failed delete says so and keeps the draft', (tester) async {
    final drafts = FakeTaskDraftRepository()
      ..stored.add(buildDraft())
      ..failWrites = true;
    await _pumpDrafts(tester, drafts);
    await tester.tap(find.byTooltip('Delete draft Essay outline'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.textContaining('storage of this phone'), findsOneWidget);
    expect(find.text('Essay outline'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('long text fits a small phone with large text '
        '(${brightness.name})', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final drafts = FakeTaskDraftRepository()
        ..stored.add(
          buildDraft(title: 'A long title ' * 12, notes: 'Many notes ' * 60),
        );
      await _pumpDrafts(tester, drafts, brightness: brightness);
      expect(tester.takeException(), isNull);
      await tester.tap(find.textContaining('A long title'));
      await tester.pumpAndSettle();
      expect(find.byType(TaskDraftFormScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

final _title = find.byKey(const Key('draftTitleField'));
final _notes = find.byKey(const Key('draftNotesField'));
final _save = find.byKey(const Key('draftSaveButton'));

/// The last database call. SQLite answers in real time, which a widget test's
/// fake time never awaits.
Future<void>? _databaseIdle;

/// Lets a save, the read after it and the frames of both finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() async => _databaseIdle);
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> _create(WidgetTester tester, String title) async {
  await tester.tap(find.byTooltip('Add draft'));
  await _settle(tester);
  await tester.enterText(_title, title);
  await tester.tap(_save);
  await _settle(tester);
}

/// The Tasks screen of one student, with the real draft repository.
Future<void> _pumpTasks(
  WidgetTester tester,
  TaskDraftRepository drafts, {
  bool online = true,
}) async {
  final tasks = FakeTaskRepository(now: () => draftTime);
  final courses = FakeCourseRepository(now: () => draftTime);
  addTearDown(tasks.close);
  addTearDown(courses.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUidProvider.overrideWithValue('student-1'),
        studentProfileProvider.overrideWithValue(
          online
              ? AsyncData(buildStudentProfile())
              : AsyncError(StateError('offline'), StackTrace.empty),
        ),
        taskRepositoryProvider.overrideWithValue(tasks),
        courseRepositoryProvider.overrideWithValue(courses),
        taskDraftRepositoryProvider.overrideWithValue(drafts),
        taskClockProvider.overrideWithValue(FixedClock(draftTime)),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: const TasksScreen()),
    ),
  );
  await _settle(tester);
}

Future<void> _pumpDrafts(
  WidgetTester tester,
  TaskDraftRepository drafts, {
  Brightness brightness = Brightness.light,
  bool pushed = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUidProvider.overrideWithValue('student-1'),
        taskDraftRepositoryProvider.overrideWithValue(drafts),
      ],
      child: MaterialApp(
        theme: brightness == Brightness.light
            ? AppTheme.light()
            : AppTheme.dark(),
        home: pushed ? const Text('Tasks') : const TaskDraftsScreen(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  if (!pushed) return;
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .push(MaterialPageRoute<void>(builder: (_) => const TaskDraftsScreen()));
  await tester.pumpAndSettle();
}

/// The real repository on SQLite, outside the fake time of a widget test.
class _RealTimeDrafts implements TaskDraftRepository {
  _RealTimeDrafts(LocalDatabase database)
    : _drafts = SqliteTaskDraftRepository(database, uid: 'student-1');

  final TaskDraftRepository _drafts;

  Future<T> _run<T>(Future<T> Function() action) => Zone.root.run(() {
    final result = action();
    _databaseIdle = result.then((_) {}, onError: (_) {});
    return result;
  });

  @override
  Future<List<TaskDraft>> list() => _run(_drafts.list);

  @override
  Future<void> add(TaskDraft draft) => _run(() => _drafts.add(draft));

  @override
  Future<void> update(TaskDraft draft) => _run(() => _drafts.update(draft));

  @override
  Future<void> delete(String draftId) => _run(() => _drafts.delete(draftId));
}
