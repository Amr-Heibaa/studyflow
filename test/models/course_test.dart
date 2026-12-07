import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';

import 'model_fixtures.dart';

void main() {
  group('Course', () {
    test('round-trips every schema field and enum value', () {
      final archivedAt = DateTime.utc(2026, 12, 2);
      final course = buildCourse(isArchived: true, archivedAt: archivedAt);

      final map = course.toMap();
      final decoded = Course.fromMap(id: course.id, map: map);

      expect(map, isNot(contains('id')));
      expect(map.keys, {
        'name',
        'code',
        'instructor',
        'creditHours',
        'difficulty',
        'color',
        'isArchived',
        'createdAt',
        'updatedAt',
        'archivedAt',
      });
      expect(map['difficulty'], 'hard');
      expect(map['archivedAt'], archivedAt);
      expect(decoded, course);
    });

    test('serializes absent optional fields as null', () {
      final course = Course(
        id: 'course-2',
        name: 'Algorithms',
        difficulty: CourseDifficulty.medium,
        color: '#14B8A6',
        isArchived: false,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

      expect(course.toMap(), containsPair('code', null));
      expect(course.toMap(), containsPair('instructor', null));
      expect(course.toMap(), containsPair('creditHours', null));
      expect(course.toMap(), containsPair('archivedAt', null));
    });

    test('rejects invalid fields and inconsistent archive state', () {
      expect(
        () => Course(
          id: '',
          name: '',
          code: '',
          instructor: '',
          creditHours: 0,
          difficulty: CourseDifficulty.easy,
          color: '635BDB',
          isArchived: true,
          createdAt: updatedAt,
          updatedAt: createdAt,
        ),
        throwsA(
          isA<ModelValidationException>().having(
            (error) => error.errors,
            'errors',
            containsAll([
              'id is required',
              'name is required',
              'code must be null or non-empty',
              'instructor must be null or non-empty',
              'creditHours must be greater than zero',
              'color must use #RRGGBB format',
              'updatedAt cannot be before createdAt',
              'archivedAt must be set only when the course is archived',
            ]),
          ),
        ),
      );
    });

    test('rejects unknown enum values from storage', () {
      final map = buildCourse().toMap()..['difficulty'] = 'extreme';

      expect(
        () => Course.fromMap(id: 'course-1', map: map),
        throwsA(isA<FormatException>()),
      );
    });

    test('round-trips every CourseDifficulty storage value', () {
      for (final difficulty in CourseDifficulty.values) {
        final course = buildCourse().copyWith(difficulty: difficulty);

        final decoded = Course.fromMap(id: course.id, map: course.toMap());

        expect(course.toMap()['difficulty'], difficulty.name);
        expect(decoded.difficulty, difficulty);
      }
    });

    test('accepts minimum credit hours and both hex letter cases', () {
      final upper = buildCourse().copyWith(creditHours: 1, color: '#AABBCC');
      final lower = buildCourse().copyWith(creditHours: 1, color: '#aabbcc');

      expect(upper.creditHours, 1);
      expect(lower.color, '#aabbcc');
    });

    test('rejects missing or wrongly typed required storage fields', () {
      final missingName = buildCourse().toMap()..remove('name');
      final wrongArchivedType = buildCourse().toMap()..['isArchived'] = 0;

      expect(
        () => Course.fromMap(id: 'course-1', map: missingName),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => Course.fromMap(id: 'course-1', map: wrongArchivedType),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => buildCourse().copyWith(color: '#FFF'),
        throwsA(isA<ModelValidationException>()),
      );
    });

    test('accepts explicit null optional storage fields', () {
      final map = buildCourse().toMap()
        ..['code'] = null
        ..['instructor'] = null
        ..['creditHours'] = null
        ..['archivedAt'] = null;

      final course = Course.fromMap(id: 'course-1', map: map);

      expect(course.code, isNull);
      expect(course.instructor, isNull);
      expect(course.creditHours, isNull);
      expect(course.archivedAt, isNull);
    });
  });
}
