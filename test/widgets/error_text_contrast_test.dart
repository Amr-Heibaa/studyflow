// SFP-47: error text on the real forms meets WCAG AA (4.5:1). Each case opens
// a form, triggers its errors and measures the painted text colour against the
// surface behind it. In-memory fakes only, no Firebase.

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/presentation/screens/availability_override_screen.dart';
import 'package:studyflow/features/calendar/presentation/screens/class_form_screen.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/features/calendar/providers/timetable_providers.dart';
import 'package:studyflow/features/courses/presentation/screens/add_edit_course_screen.dart';
import 'package:studyflow/features/courses/providers/course_providers.dart';
import 'package:studyflow/features/study_tracking/presentation/screens/manual_study_log_screen.dart';
import 'package:studyflow/features/tasks/presentation/screens/add_edit_task_screen.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import '../auth/fake_auth_repository.dart';
import '../models/calendar_fake_repositories.dart';
import '../models/fake_repositories.dart';
import '../models/model_fixtures.dart';
import 'test_harness.dart';

final _now = DateTime(2026, 12, 14, 10);

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return la > lb ? (la + 0.05) / (lb + 0.05) : (lb + 0.05) / (la + 0.05);
}

/// The nearest filled Material behind [element]: page, card or dialog.
Color _surfaceBehind(Element element) {
  Color? color;
  element.visitAncestorElements((ancestor) {
    final widget = ancestor.widget;
    if (widget is Material && widget.type != MaterialType.transparency) {
      color = widget.color;
    }
    return color == null;
  });
  return color!;
}

/// Expects every shown [messages] text to be an error-coloured text with at
/// least 4.5:1 contrast.
void _expectReadable(WidgetTester tester, List<Finder> messages) {
  for (final message in messages) {
    expect(message, findsOneWidget);
    final element = tester.element(message);
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: message,
        matching: find.byType(RichText),
        matchRoot: true,
      ),
    );
    final color = paragraph.text.style!.color!;
    expect(color, Theme.of(element).colorScheme.error);
    expect(
      _contrast(color, _surfaceBehind(element)),
      greaterThanOrEqualTo(4.5),
      reason: '$message',
    );
  }
}

Future<void> _pumpForm(
  WidgetTester tester,
  Widget form,
  Brightness brightness,
) async {
  final courses = FakeCourseRepository(now: () => _now, seed: [buildCourse()]);
  final tasks = FakeTaskRepository(now: () => _now);
  addTearDown(courses.close);
  addTearDown(tasks.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUidProvider.overrideWithValue('student-1'),
        courseRepositoryProvider.overrideWithValue(courses),
        taskRepositoryProvider.overrideWithValue(tasks),
        classRepositoryProvider.overrideWithValue(FakeClassRepository()),
        availabilityRepositoryProvider.overrideWithValue(
          FakeAvailabilityRepository(now: () => _now),
        ),
        calendarClockProvider.overrideWithValue(FixedClock(_now)),
        taskClockProvider.overrideWithValue(FixedClock(_now)),
      ],
      child: MaterialApp(
        theme: brightness == Brightness.light
            ? AppTheme.light()
            : AppTheme.dark(),
        home: form,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Tall enough that a whole form is laid out without scrolling.
void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  for (final brightness in Brightness.values) {
    group('${brightness.name} theme', () {
      testWidgets('login fields', (tester) async {
        _useTallScreen(tester);
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await pumpStudyFlowApp(tester);
        await _tap(tester, 'loginSubmit');
        _expectReadable(tester, [
          find.text('Enter your email.'),
          find.text('Enter your password.'),
        ]);
      });

      testWidgets('task form (S12)', (tester) async {
        _useTallScreen(tester);
        await _pumpForm(
          tester,
          const AddEditTaskScreen(timeZoneId: 'Africa/Cairo'),
          brightness,
        );
        await _tap(tester, 'taskSaveButton');
        _expectReadable(tester, [
          find.text('Enter a positive number of minutes.'),
        ]);
      });

      testWidgets('course form (S08)', (tester) async {
        _useTallScreen(tester);
        await _pumpForm(tester, const AddEditCourseScreen(), brightness);
        await _tap(tester, 'courseSaveButton');
        _expectReadable(tester, [find.text('Course name is required.')]);
      });

      testWidgets('class form (S14)', (tester) async {
        _useTallScreen(tester);
        await _pumpForm(tester, const ClassFormScreen(), brightness);
        await _tap(tester, 'saveClass');
        _expectReadable(tester, [
          find.text('Choose a course.'),
          find.text('Choose a day.'),
        ]);
      });

      testWidgets('date change form (S15)', (tester) async {
        _useTallScreen(tester);
        await _pumpForm(
          tester,
          AvailabilityOverrideScreen(date: LocalDate(2026, 12, 14)),
          brightness,
        );
        await _tap(tester, 'saveOverride');
        _expectReadable(tester, [find.byKey(const Key('overrideError'))]);
      });

      testWidgets('manual study log', (tester) async {
        _useTallScreen(tester);
        await _pumpForm(tester, const ManualStudyLogScreen(), brightness);
        await tester.enterText(
          find.byKey(const Key('manualLogMinutesField')),
          '',
        );
        await _tap(tester, 'manualLogSaveButton');
        _expectReadable(tester, [find.textContaining('hoose a course')]);
      });
    });
  }

  testWidgets('light theme: profile form (S24), on a card', (tester) async {
    _useTallScreen(tester);
    await pumpStudyFlowApp(
      tester,
      auth: FakeAuthRepository(
        signedIn: const AuthUser(uid: 'uid-p', email: 'mona@example.test'),
      ),
    );
    await tester.tap(find.byKey(const Key('profileButton')).hitTestable());
    await tester.pumpAndSettle();
    await _tap(tester, 'editProfile');
    await tester.enterText(find.byKey(const Key('profileName')), ' ');
    await _tap(tester, 'saveProfile');
    _expectReadable(tester, [find.text('Enter your full name.')]);
  });
}
