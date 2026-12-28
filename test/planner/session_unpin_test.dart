import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/planner/domain/planner_repository.dart';
import 'package:studyflow/features/planner/domain/session_unpin.dart';
import 'package:studyflow/models/study_session.dart';

void main() {
  final now = DateTime.utc(2026, 12, 14, 8);
  StudySession session({
    bool pinned = true,
    SessionStatus status = SessionStatus.planned,
    Duration offset = const Duration(minutes: 1),
  }) => StudySession(
    id: 's',
    taskId: 't',
    courseId: 'c',
    startAt: now.add(offset),
    endAt: now.add(offset + const Duration(minutes: 30)),
    plannedMinutes: 30,
    status: status,
    isPinned: pinned,
    planRevision: 1,
  );

  test('future planned pin is eligible; already unpinned is a no-op', () {
    expect(validateUnpin(session(), now), isTrue);
    expect(validateUnpin(session(pinned: false), now), isFalse);
  });

  test('missing session is refused', () {
    expect(
      () => validateUnpin(null, now),
      throwsA(isA<InvalidUnpinException>()),
    );
  });

  for (final offset in [
    Duration.zero,
    const Duration(minutes: -1),
    const Duration(hours: -1),
  ]) {
    for (final pinned in [true, false]) {
      test('not strictly future is refused ($offset, pinned=$pinned)', () {
        expect(
          () => validateUnpin(session(pinned: pinned, offset: offset), now),
          throwsA(isA<InvalidUnpinException>()),
        );
      });
    }
  }

  for (final status in SessionStatus.values.where(
    (s) => s != SessionStatus.planned,
  )) {
    test('non-planned $status is refused even with future time', () {
      expect(
        () => validateUnpin(session(status: status), now),
        throwsA(isA<InvalidUnpinException>()),
      );
    });
  }

  test('eligibility compares instants rather than device time zone', () {
    expect(validateUnpin(session(), now.toLocal()), isTrue);
    expect(
      () => validateUnpin(session(offset: Duration.zero), now.toLocal()),
      throwsA(isA<InvalidUnpinException>()),
    );
  });
}
