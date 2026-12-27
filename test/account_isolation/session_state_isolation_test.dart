// SF-034 (SFP-38): state that no other isolation test names: the calendar
// view, one task by ID, the task filter and the first-time-setup answer.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/calendar/providers/calendar_providers.dart';
import 'package:studyflow/features/onboarding/providers/onboarding_providers.dart';
import 'package:studyflow/features/tasks/providers/task_providers.dart';
import 'package:studyflow/models/models.dart';

import 'account_fixtures.dart';

void main() {
  setUpAll(TimeZoneBootstrap.initialize);

  for (final mode in [ReadMode.waiting, ReadMode.failing]) {
    test('A→B→A while B is ${mode.name} shows only the account\'s own '
        'state', () async {
      final accounts = TwoAccounts(signedIn: accountA)
        ..b.mode = mode
        ..b.setupDone = false;
      final container = ProviderContainer(
        overrides: accounts.overrides,
        retry: (_, _) => null,
      );
      addTearDown(container.dispose);
      container
        ..listen(currentUidProvider, (_, _) {})
        ..listen(calendarViewProvider, (_, _) {})
        ..listen(taskByIdProvider('task-A'), (_, _) {})
        ..listen(taskByIdProvider('task-B'), (_, _) {})
        ..listen(firstTimeSetupProvider, (_, _) {});
      await pumpEventQueue();
      expect(container.read(taskByIdProvider('task-A')), isNotNull);
      expect(container.read(firstTimeSetupProvider), FirstTimeSetup.done);
      container
          .read(calendarViewProvider.notifier)
          .select(LocalDate(2026, 12, 24), mode: CalendarViewMode.week);

      await accounts.signOut();
      await accounts.signIn(accounts.b);
      await pumpEventQueue();
      expect(container.read(taskByIdProvider('task-A')), isNull);
      expect(container.read(calendarViewProvider).selected, isNull);
      expect(container.read(calendarViewProvider).mode, CalendarViewMode.day);
      expect(
        container.read(firstTimeSetupProvider),
        mode == ReadMode.waiting
            ? FirstTimeSetup.checking
            : FirstTimeSetup.done, // D-P14: a failed read never traps
      );

      // B's late answer is B's own, setup included.
      accounts.b.deliver();
      if (mode == ReadMode.waiting) {
        await pumpEventQueue();
        expect(container.read(taskByIdProvider('task-B')), isNotNull);
        expect(container.read(firstTimeSetupProvider), FirstTimeSetup.required);
      }

      await accounts.signOut();
      await accounts.signIn(accounts.a);
      await pumpEventQueue();
      expect(container.read(taskByIdProvider('task-A')), isNotNull);
      expect(container.read(taskByIdProvider('task-B')), isNull);
      expect(container.read(firstTimeSetupProvider), FirstTimeSetup.done);
    });
  }
}
