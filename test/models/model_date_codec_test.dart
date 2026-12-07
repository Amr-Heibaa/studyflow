import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';

import 'model_fixtures.dart';

void main() {
  group('ModelDateCodec', () {
    test('default codec keeps pure DateTime values unchanged', () {
      final value = DateTime.utc(2026, 12, 6, 12, 30);

      final encoded = ModelDateCodec.dateTime.encode(value);
      final decoded = ModelDateCodec.dateTime.decode(encoded);

      expect(encoded, same(value));
      expect(decoded, same(value));
    });

    test('default codec rejects storage-specific timestamp values', () {
      expect(
        () => ModelDateCodec.dateTime.decode(1765024200000),
        throwsA(isA<FormatException>()),
      );
    });

    test('fromMap identifies a missing required timestamp', () {
      expect(
        () => StudentProfile.fromMap(
          uid: 'student-1',
          map: {
            'fullName': 'Student',
            'email': 'student@example.com',
            'timeZone': 'Africa/Cairo',
            'onboardingCompleted': false,
            'updatedAt': DateTime.utc(2026, 12, 6),
          },
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('createdAt'),
          ),
        ),
      );
    });

    test('repository codec may resolve a pending required timestamp', () {
      final fallback = createdAt;
      final map = buildStudentProfile().toMap()..['createdAt'] = null;
      final codec = ModelDateCodec(
        encode: (value) => value,
        decode: (value) => value == null ? fallback : value as DateTime,
      );

      final profile = StudentProfile.fromMap(
        uid: 'student-1',
        map: map,
        dateCodec: codec,
      );

      expect(profile.createdAt, fallback);
    });

    test('all models normalize adapter and constructor dates to UTC', () {
      final localInstant = DateTime(2026, 12, 6, 12, 30);
      final codec = ModelDateCodec(
        encode: (value) => value.millisecondsSinceEpoch,
        decode: (value) => DateTime.fromMillisecondsSinceEpoch(value as int),
      );

      final profileMap = buildStudentProfile().toMap(dateCodec: codec);
      final courseMap = buildCourse().toMap(dateCodec: codec);
      final taskMap = buildAcademicTask().toMap(dateCodec: codec);
      final profile = StudentProfile.fromMap(
        uid: 'student-1',
        map: profileMap,
        dateCodec: codec,
      );
      final course = Course.fromMap(
        id: 'course-1',
        map: courseMap,
        dateCodec: codec,
      );
      final task = AcademicTask.fromMap(
        id: 'task-1',
        map: taskMap,
        dateCodec: codec,
      );
      final direct = buildAcademicTask(taskDeadline: localInstant);

      expect(profile.createdAt.isUtc, isTrue);
      expect(course.createdAt.isUtc, isTrue);
      expect(task.deadline.isUtc, isTrue);
      expect(direct.deadline.isUtc, isTrue);
      expect(direct.deadline.isAtSameMomentAs(localInstant), isTrue);
    });
  });
}
