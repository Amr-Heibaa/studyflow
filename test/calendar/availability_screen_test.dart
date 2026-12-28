// SF-015 (SFP-19): Study availability screen (S15) and date-change editor,
// driven by the in-memory FakeAvailabilityRepository. No Firebase.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/calendar/presentation/screens/availability_override_screen.dart';
import 'package:studyflow/features/calendar/presentation/screens/study_availability_screen.dart';
import 'package:studyflow/features/calendar/providers/availability_providers.dart';
import 'package:studyflow/models/availability_override.dart';
import 'package:studyflow/models/calendar_validation.dart';
import 'package:studyflow/models/local_date.dart';
import 'package:studyflow/models/minute_range.dart';
import 'package:studyflow/models/study_availability.dart';

import '../models/calendar_fake_repositories.dart';

final _now = DateTime.utc(2026, 12, 10, 8);
final _today = LocalDate(2026, 12, 10);

Future<void> _pump(
  WidgetTester tester,
  FakeAvailabilityRepository repo, {
  Widget home = const StudyAvailabilityScreen(),
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        availabilityRepositoryProvider.overrideWithValue(repo),
        calendarClockProvider.overrideWithValue(FixedClock(_now)),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: home),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _inDay(int day, Finder matching) =>
    find.descendant(of: find.byKey(Key('day-$day')), matching: matching);

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  late FakeAvailabilityRepository repo;

  setUp(() => repo = FakeAvailabilityRepository(now: () => _now));

  group('weekly tab', () {
    testWidgets('new account shows an empty week and nothing to save', (
      tester,
    ) async {
      await _pump(tester, repo);

      expect(find.textContaining('No study time yet'), findsOneWidget);
      expect(_inDay(1, find.text('Not available')), findsOneWidget);
      final save = tester.widget<FilledButton>(
        find.byKey(const Key('saveWeekly')),
      );
      expect(save.onPressed, isNull);
    });

    testWidgets('adding a slot and saving persists it and bumps the revision', (
      tester,
    ) async {
      await _pump(tester, repo);

      await tester.tap(_inDay(6, find.text('Add time')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rangeOk'))); // default 09:00–11:00
      await tester.pumpAndSettle();

      expect(_inDay(6, find.text('09:00–11:00')), findsOneWidget);
      expect(find.text('Total: 2 h per week'), findsOneWidget);
      expect(repo.inputRevision, 0, reason: 'nothing saved before Save');

      await tester.tap(find.byKey(const Key('saveWeekly')));
      await tester.pumpAndSettle();

      expect(repo.weekly.slotsFor(6), [MinuteRange(540, 660)]);
      for (final day in weekDays.skip(1)) {
        expect(repo.weekly.slotsFor(day), isEmpty);
      }
      expect(repo.inputRevision, 1);
      expect(find.text('Weekly availability saved.'), findsOneWidget);
    });

    testWidgets('an overlapping slot is merged and the student is told', (
      tester,
    ) async {
      repo = FakeAvailabilityRepository(
        now: () => _now,
        weekly: StudyAvailability(
          days: {
            6: [MinuteRange(600, 720)], // 10:00–12:00
          },
          updatedAt: _now,
        ),
      );
      await _pump(tester, repo);
      expect(_inDay(6, find.text('10:00–12:00')), findsOneWidget);

      await tester.tap(_inDay(6, find.text('Add time')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rangeOk'))); // 09:00–11:00
      await tester.pumpAndSettle();

      expect(_inDay(6, find.text('09:00–12:00')), findsOneWidget);
      expect(_inDay(6, find.text('10:00–12:00')), findsNothing);
      expect(
        find.text('Overlapping times were merged into one.'),
        findsOneWidget,
      );
    });

    testWidgets('removing a slot and saving clears the day', (tester) async {
      repo = FakeAvailabilityRepository(
        now: () => _now,
        weekly: StudyAvailability(
          days: {
            6: [MinuteRange(540, 660)],
          },
          updatedAt: _now,
        ),
      );
      await _pump(tester, repo);

      await tester.tap(_inDay(6, find.byTooltip('Remove 09:00–11:00')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('saveWeekly')));
      await tester.pumpAndSettle();

      expect(repo.weekly.slotsFor(6), isEmpty);
      expect(repo.inputRevision, 1);
    });
  });

  group('date changes tab', () {
    testWidgets('shows an empty state when there are no date changes', (
      tester,
    ) async {
      await _pump(tester, repo);
      await tester.tap(find.text('Date changes'));
      await tester.pumpAndSettle();

      expect(find.text('No date changes'), findsOneWidget);
    });

    testWidgets('lists upcoming changes with what they do', (tester) async {
      repo = FakeAvailabilityRepository(
        now: () => _now,
        overrides: [
          AvailabilityOverride(
            localDate: _today.addDays(5),
            availableSlots: const [],
            updatedAt: _now,
          ),
          AvailabilityOverride(
            localDate: _today.addDays(2),
            blockedSlots: [MinuteRange(840, 900)],
            updatedAt: _now,
          ),
          AvailabilityOverride(
            localDate: _today.addDays(-1), // past: not shown
            availableSlots: const [],
            updatedAt: _now,
          ),
        ],
      );
      await _pump(tester, repo);
      await tester.tap(find.text('Date changes'));
      await tester.pumpAndSettle();

      expect(find.text('Not available all day'), findsOneWidget);
      expect(find.text('Usual times · busy 14:00–15:00'), findsOneWidget);
      expect(find.byKey(Key('override-${_today.addDays(-1)}')), findsNothing);
      // Ordered by date.
      final first = tester.getTopLeft(
        find.byKey(Key('override-${_today.addDays(2)}')),
      );
      final second = tester.getTopLeft(
        find.byKey(Key('override-${_today.addDays(5)}')),
      );
      expect(first.dy, lessThan(second.dy));
    });
  });

  group('date change editor', () {
    final date = LocalDate(2026, 12, 14); // a Monday

    testWidgets('"Not available" saves an explicit empty override', (
      tester,
    ) async {
      await _pump(tester, repo, home: AvailabilityOverrideScreen(date: date));

      await tester.tap(find.text('Not available'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('saveOverride')));
      await tester.pumpAndSettle();

      final saved = repo.overridesBetween(date, date.addDays(1)).single;
      expect(saved.availableSlots, isEmpty);
      expect(saved.availableSlots, isNotNull);
      expect(saved.blockedSlots, isEmpty);
      expect(repo.inputRevision, 1);
    });

    testWidgets('"Different" without times is rejected', (tester) async {
      await _pump(tester, repo, home: AvailabilityOverrideScreen(date: date));

      await tester.tap(find.text('Different'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('saveOverride')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('overrideError')), findsOneWidget);
      expect(repo.overridesBetween(date, date.addDays(1)), isEmpty);
      expect(repo.inputRevision, 0);
    });

    testWidgets('"Different" saves replacement times', (tester) async {
      await _pump(tester, repo, home: AvailabilityOverrideScreen(date: date));

      await tester.tap(find.text('Different'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('availableEditor')),
          matching: find.text('Add time'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rangeOk')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('saveOverride')));
      await tester.pumpAndSettle();

      final saved = repo.overridesBetween(date, date.addDays(1)).single;
      expect(saved.availableSlots, [MinuteRange(540, 660)]);
    });

    testWidgets('"Usual" with no busy time changes nothing and is rejected', (
      tester,
    ) async {
      await _pump(tester, repo, home: AvailabilityOverrideScreen(date: date));

      await tester.tap(find.byKey(const Key('saveOverride')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('overrideError')), findsOneWidget);
      expect(repo.inputRevision, 0);
    });

    testWidgets('"Usual" shows the weekly times for that weekday', (
      tester,
    ) async {
      repo = FakeAvailabilityRepository(
        now: () => _now,
        weekly: StudyAvailability(
          days: {
            1: [MinuteRange(1080, 1200)],
          },
          updatedAt: _now,
        ),
      );
      await _pump(tester, repo, home: AvailabilityOverrideScreen(date: date));

      expect(find.text('Usual Monday times'), findsOneWidget);
      expect(find.text('18:00–20:00'), findsOneWidget);
    });

    testWidgets('removing an existing change asks first, then deletes it', (
      tester,
    ) async {
      final existing = AvailabilityOverride(
        localDate: date,
        availableSlots: const [],
        updatedAt: _now,
      );
      repo = FakeAvailabilityRepository(now: () => _now, overrides: [existing]);
      await _pump(
        tester,
        repo,
        home: AvailabilityOverrideScreen(date: date, existing: existing),
      );

      expect(
        tester
            .widget<SegmentedButton<OverrideMode>>(
              find.byKey(const Key('overrideMode')),
            )
            .selected,
        {OverrideMode.unavailable},
      );

      await tester.tap(find.byKey(const Key('deleteOverride')));
      await tester.pumpAndSettle();
      expect(find.text('Remove date change?'), findsOneWidget);
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();

      expect(repo.overridesBetween(date, date.addDays(1)), isEmpty);
      expect(repo.inputRevision, 1);
    });
  });
}
