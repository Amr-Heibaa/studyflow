import '../../../models/study_session.dart';
import 'planner_repository.dart';

/// Returns whether a write is needed, or throws when unpinning is refused.
/// Compare actual stored instants (D-037), not profile-wall-clock carriers.
bool validateUnpin(StudySession? session, DateTime now) {
  if (session == null) {
    throw const InvalidUnpinException('This session no longer exists.');
  }
  if (session.status != SessionStatus.planned ||
      !session.startAt.isAfter(now)) {
    throw const InvalidUnpinException(
      'Only future planned sessions can be unpinned.',
    );
  }
  return session.isPinned;
}
