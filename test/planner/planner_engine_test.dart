// Engine regression tests TC-01 … TC-18 (docs/SCHEDULING_ENGINE.md).
//
// SKELETON ONLY (SF-005). The engine does not exist yet, so every test is
// skipped with the task that will implement it. A skipped test is NOT a pass.
// Remove `skip:` and write the body when the owning task lands.
import 'package:flutter_test/flutter_test.dart';

String _notYet(String task) => 'Not implemented yet — $task';

void main() {
  group('Planner engine regression', () {
    test(
      'TC-01 normal week with enough free time (normalWeekFixture)',
      () {},
      skip: _notYet('SF-019'),
    );
    test(
      'TC-02 no availability ⇒ no sessions, shortage warnings',
      () {},
      skip: _notYet('SF-019'),
    );
    test(
      'TC-03 partial shortage ⇒ partial allocation + warning (shortageFixture)',
      () {},
      skip: _notYet('SF-019'),
    );
    test(
      'TC-04 no session overlaps a class instance',
      () {},
      skip: _notYet('SF-017'),
    );
    test(
      'TC-05 65 min with 50-min sessions ⇒ 50 + 15',
      () {},
      skip: _notYet('SF-019'),
    );
    test(
      'TC-06 logged + planned ≤ daily limit',
      () {},
      skip: _notYet('SF-017'),
    );
    test(
      'TC-07 missed session ⇒ recovery proposal, accepted plan unchanged',
      () {},
      skip: _notYet('SF-026'),
    );
    test(
      'TC-08 imminent deadline protection (imminentDeadlineFixture)',
      () {},
      skip: _notYet('SF-018'),
    );
    test(
      'TC-09 invalid manual move refused with reason',
      () {},
      skip: _notYet('SF-025'),
    );
    test('TC-10 completed task not scheduled', () {}, skip: _notYet('SF-019'));
    test(
      'TC-11 invalid/oversized pins flagged, total ≤ remaining (pinnedFixture)',
      () {},
      skip: _notYet('SF-019'),
    );
    test(
      'TC-12 rejecting a proposal keeps the current plan',
      () {},
      skip: _notYet('SF-025'),
    );
    test(
      'TC-13 timer finish recorded twice ⇒ one log',
      () {},
      skip: _notYet('SF-027 / SF-026'),
    );
    test(
      'TC-14 overdue boundary at the exact deadline',
      () {},
      skip: _notYet('SF-019, needs decision D-P03'),
    );
    test(
      'TC-15 remaining 0 but incomplete ⇒ prompt, not scheduled',
      () {},
      skip: _notYet('SF-019'),
    );
    test(
      'TC-16 stale proposal ⇒ acceptance rejected',
      () {},
      skip: _notYet('SF-024'),
    );
    test(
      'TC-17 deadline beyond 7 days ⇒ backlog note',
      () {},
      skip: _notYet('SF-019'),
    );
    test(
      'TC-18 break buffers incl. next to pinned sessions (pinnedFixture)',
      () {},
      skip: _notYet('SF-017'),
    );
  });
}
