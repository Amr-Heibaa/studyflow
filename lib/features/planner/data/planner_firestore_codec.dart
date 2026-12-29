import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/services/firestore_date_codec.dart';
import '../../../models/model_parsing.dart';
import '../../../models/planner_state.dart';
import '../../../models/study_session.dart';

// Reads planner state from Firestore fields.
PlannerState decodePlannerState(Map<String, Object?> data) {
  final plan = readInt(data, 'planRevision');
  final input = readInt(data, 'inputRevision');
  final generated = readInt(data, 'generatedFromInputRevision');
  final start = readOptionalDateTime(data, 'horizonStart', firestoreDateCodec);
  final end = readOptionalDateTime(data, 'horizonEnd', firestoreDateCodec);
  if (plan < 0 ||
      input < 0 ||
      generated < 0 ||
      generated > input ||
      (start == null) != (end == null) ||
      (start != null && !end!.isAfter(start))) {
    throw const FormatException('Invalid planner state.');
  }
  return PlannerState(
    planRevision: plan,
    inputRevision: input,
    generatedFromInputRevision: generated,
    horizonStart: start,
    horizonEnd: end,
    lastAcceptedAt: readOptionalDateTime(
      data,
      'lastAcceptedAt',
      firestoreDateCodec,
    ),
  );
}

// Reads a study session from Firestore fields.
StudySession decodeStudySession(String id, Map<String, Object?> data) {
  final taskId = readString(data, 'taskId');
  final courseId = readString(data, 'courseId');
  final start = readDateTime(data, 'startAt', firestoreDateCodec);
  final end = readDateTime(data, 'endAt', firestoreDateCodec);
  final minutes = readInt(data, 'plannedMinutes');
  final revision = readInt(data, 'planRevision');
  if (id.isEmpty ||
      taskId.isEmpty ||
      courseId.isEmpty ||
      revision < 0 ||
      minutes <= 0 ||
      end.difference(start) != Duration(minutes: minutes)) {
    throw const FormatException('Invalid study session.');
  }
  return StudySession(
    id: id,
    taskId: taskId,
    courseId: courseId,
    startAt: start,
    endAt: end,
    plannedMinutes: minutes,
    status: readEnum(data, 'status', SessionStatus.values),
    isPinned: readBool(data, 'isPinned'),
    planRevision: revision,
  );
}

// Converts a new session to storage fields.
Map<String, Object?> encodeNewSession(StudySession session, DateTime now) => {
  'taskId': session.taskId,
  'courseId': session.courseId,
  'startAt': Timestamp.fromDate(session.startAt),
  'endAt': Timestamp.fromDate(session.endAt),
  'plannedMinutes': session.plannedMinutes,
  'status': session.status.name,
  'isPinned': session.isPinned,
  'planRevision': session.planRevision,
  'createdAt': Timestamp.fromDate(now),
  'updatedAt': Timestamp.fromDate(now),
};

// Checks whether both planner revisions match.
bool sameRevisions(PlannerState a, PlannerState b) =>
    a.inputRevision == b.inputRevision && a.planRevision == b.planRevision;
