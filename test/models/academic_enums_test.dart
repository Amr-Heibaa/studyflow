import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';

void main() {
  test('academic enum storage values are pinned to the database contract', () {
    expect(CourseDifficulty.values.map((value) => value.name), [
      'easy',
      'medium',
      'hard',
    ]);
    expect(AcademicTaskType.values.map((value) => value.name), [
      'assignment',
      'quiz',
      'exam',
      'project',
      'revision',
      'other',
    ]);
    expect(AcademicTaskPriority.values.map((value) => value.name), [
      'low',
      'medium',
      'high',
    ]);
    expect(AcademicTaskStatus.values.map((value) => value.name), [
      'pending',
      'inProgress',
      'completed',
    ]);
    expect(AcademicTaskSource.values.map((value) => value.name), [
      'manual',
      'ocr',
    ]);
  });
}
