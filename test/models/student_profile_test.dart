import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/models/models.dart';

import 'model_fixtures.dart';

void main() {
  group('StudentProfile', () {
    test('serializes schema fields and keeps uid in the document path', () {
      final profile = buildStudentProfile();

      final map = profile.toMap();
      final decoded = StudentProfile.fromMap(uid: profile.uid, map: map);

      expect(map, isNot(contains('uid')));
      expect(map.keys, {
        'fullName',
        'email',
        'university',
        'timeZone',
        'onboardingCompleted',
        'createdAt',
        'updatedAt',
      });
      expect(decoded, profile);
    });

    test('serializes an absent university as null and can clear it', () {
      final profile = buildStudentProfile().copyWith(university: null);

      expect(profile.university, isNull);
      expect(profile.toMap(), containsPair('university', null));
    });

    test('rejects missing required values and reversed timestamps', () {
      expect(
        () => StudentProfile(
          uid: '',
          fullName: ' ',
          email: '',
          university: '',
          timeZone: '',
          onboardingCompleted: false,
          createdAt: updatedAt,
          updatedAt: createdAt,
        ),
        throwsA(
          isA<ModelValidationException>().having(
            (error) => error.errors,
            'errors',
            containsAll([
              'uid is required',
              'fullName is required',
              'email is required',
              'university must be null or non-empty',
              'timeZone is required',
              'updatedAt cannot be before createdAt',
            ]),
          ),
        ),
      );
    });

    test('supports a repository-supplied timestamp codec', () {
      final profile = buildStudentProfile();
      final codec = ModelDateCodec(
        encode: (value) => value.microsecondsSinceEpoch,
        decode: (value) =>
            DateTime.fromMicrosecondsSinceEpoch(value as int, isUtc: true),
      );

      final map = profile.toMap(dateCodec: codec);
      final decoded = StudentProfile.fromMap(
        uid: profile.uid,
        map: map,
        dateCodec: codec,
      );

      expect(map['createdAt'], createdAt.microsecondsSinceEpoch);
      expect(decoded, profile);
    });
  });
}
