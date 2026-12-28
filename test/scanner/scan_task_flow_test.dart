import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/shell_destinations.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/scanner/presentation/screens/academic_scanner_screen.dart';
import 'package:studyflow/features/scanner/presentation/screens/extracted_task_review_screen.dart';
import 'package:studyflow/features/scanner/providers/scanner_providers.dart';
import 'package:studyflow/features/tasks/presentation/screens/tasks_screen.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../auth/fake_auth_repository.dart';
import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';
import '../widgets/test_harness.dart';
import 'scanner_test_support.dart';

/// Tasks → Scan task → S19 → S20 → Tasks in the real app shell.
void main() {
  const text = 'TEST-101\nAssignment 2: Login\nDeadline: 15/01/2027 11:59 PM';
  final now = DateTime.utc(2026, 12, 12);

  late Directory folder;
  late FakeScanImageSource source;
  late FakeTextRecognitionService ocr;
  late FakeTaskRepository tasks;
  late FakeAuthRepository auth;
  late String image;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('scan_flow_');
    image = (await writeFile('${folder.path}/a.png')).path;
    source = FakeScanImageSource();
    ocr = FakeTextRecognitionService();
    tasks = FakeTaskRepository(now: () => now);
    auth = FakeAuthRepository(
      signedIn: const AuthUser(uid: 'student-1', email: 'a@example.test'),
    );
  });
  tearDown(() => folder.delete(recursive: true));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.pumpAndSettle();
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<ProviderContainer> openScanner(WidgetTester tester) async {
    final courses = FakeCourseRepository(now: () => now, seed: [buildCourse()]);
    addTearDown(tasks.close);
    addTearDown(courses.close);
    await pumpStudyFlowApp(
      tester,
      auth: auth,
      overrides: [
        taskRepositoryProvider.overrideWithValue(tasks),
        courseRepositoryProvider.overrideWithValue(courses),
        scanImageSourceProvider.overrideWithValue(source),
        scanImageStoreProvider.overrideWithValue(FakeScanImageStore()),
        textRecognitionServiceFactoryProvider.overrideWithValue(() => ocr),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );
    container.read(shellTabProvider.notifier).select(ShellTab.tasks);
    await tap(tester, find.byKey(const Key('scanTaskButton')));
    return container;
  }

  Future<void> scan(WidgetTester tester) async {
    source.returns(image);
    ocr.returns(text);
    await tap(tester, find.byKey(const Key('scannerGalleryButton')));
    await tap(tester, find.byKey(const Key('scannerScanButton')));
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.enterText(find.byKey(const Key('reviewEstimateField')), '60');
    await tap(tester, find.byKey(const Key('reviewPriority_medium')));
    await tap(tester, find.byKey(const Key('reviewConfirmedCheckbox')));
    await tap(tester, find.byKey(const Key('reviewSaveButton')));
  }

  testWidgets('a confirmed scan returns to Tasks with one new task', (
    tester,
  ) async {
    await openScanner(tester);
    await scan(tester);
    expect(find.byType(ExtractedTaskReviewScreen), findsOneWidget);
    expect(tasks.values, isEmpty);

    await confirm(tester);
    expect(tasks.values.single.source, AcademicTaskSource.ocr);
    expect(find.byType(AcademicScannerScreen), findsNothing);
    expect(find.byType(TasksScreen), findsOneWidget);
    expect(find.text('Task saved.'), findsOneWidget);
    expect(find.text('Assignment 2: Login'), findsOneWidget);
  });

  testWidgets('discarding returns to an empty scanner that can scan again', (
    tester,
  ) async {
    await openScanner(tester);
    await scan(tester);
    await tap(tester, find.byKey(const Key('reviewDiscardButton')));
    await tap(tester, find.text('Discard').last);
    expect(find.byType(AcademicScannerScreen), findsOneWidget);
    expect(find.text('No image selected'), findsOneWidget);
    expect(tasks.values, isEmpty);

    await scan(tester);
    await confirm(tester);
    expect(tasks.values, hasLength(1));
  });

  testWidgets('a repeated handoff opens one review', (tester) async {
    await openScanner(tester);
    final handOff = tester
        .widget<AcademicScannerScreen>(find.byType(AcademicScannerScreen))
        .onTextRecognized!;
    handOff(text);
    handOff('Quiz 9');
    await tester.pumpAndSettle();
    expect(
      find.byType(ExtractedTaskReviewScreen, skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('Assignment 2: Login'), findsOneWidget);
  });

  testWidgets('signing out closes the review and drops the draft', (
    tester,
  ) async {
    await openScanner(tester);
    await scan(tester);
    await auth.logout();
    await tester.pumpAndSettle();
    expect(find.byType(ExtractedTaskReviewScreen), findsNothing);
    expect(find.byType(AcademicScannerScreen), findsNothing);
    expect(find.text('Assignment 2: Login'), findsNothing);
    expect(tasks.values, isEmpty);
  });
}
