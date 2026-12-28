import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/auth/data/initial_account_documents.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/auth/domain/auth_validators.dart';
import 'package:studyflow/models/student_profile.dart';
import 'package:studyflow/models/user_settings.dart';

void main() {
  group('AuthValidators', () {
    test('full name', () {
      expect(AuthValidators.fullName(''), isNotNull);
      expect(AuthValidators.fullName('   '), isNotNull);
      expect(AuthValidators.fullName('a' * 101), isNotNull);
      expect(AuthValidators.fullName(' Alex Rivera '), isNull);
    });

    test('email', () {
      for (final bad in ['', 'alex', 'alex@', '@x.io', 'a b@x.io', 'a@x']) {
        expect(AuthValidators.email(bad), isNotNull, reason: bad);
      }
      expect(AuthValidators.email(' alex@uni.edu '), isNull);
    });

    test('login password only checks presence', () {
      expect(AuthValidators.loginPassword(''), isNotNull);
      expect(AuthValidators.loginPassword('x'), isNull);
    });

    test('new password policy: 8+, a number, a capital letter', () {
      expect(AuthValidators.newPassword(''), 'Enter a password.');
      expect(AuthValidators.newPassword('Abc1'), contains('8'));
      expect(AuthValidators.newPassword('Abcdefgh'), contains('number'));
      expect(AuthValidators.newPassword('abcdefg1'), contains('capital'));
      expect(AuthValidators.newPassword('Abcdefg1'), isNull);
    });

    test('confirm password must match', () {
      expect(AuthValidators.confirmPassword('', 'Abcdefg1'), isNotNull);
      expect(AuthValidators.confirmPassword('Abcdefg2', 'Abcdefg1'), isNotNull);
      expect(AuthValidators.confirmPassword('Abcdefg1', 'Abcdefg1'), isNull);
    });

    test('strength meter', () {
      expect(AuthValidators.passwordStrength(''), 0);
      expect(AuthValidators.passwordStrength('abcdefgh'), 1);
      expect(AuthValidators.passwordStrength('Abcdefg1'), 3);
      expect(AuthValidators.passwordStrength('Abcdefg1!'), 4);
    });
  });

  group('Firebase error mapping is safe', () {
    test('wrong email and wrong password give the same message', () {
      final codes = {
        for (final c in [
          'invalid-credential',
          'wrong-password',
          'user-not-found',
          'INVALID_LOGIN_CREDENTIALS',
        ])
          mapFirebaseAuthCode(c),
      };
      expect(codes, {AuthErrorCode.invalidCredentials});
    });

    test('known codes', () {
      expect(
        mapFirebaseAuthCode('email-already-in-use'),
        AuthErrorCode.emailAlreadyInUse,
      );
      expect(mapFirebaseAuthCode('invalid-email'), AuthErrorCode.invalidEmail);
      expect(mapFirebaseAuthCode('weak-password'), AuthErrorCode.weakPassword);
      expect(
        mapFirebaseAuthCode('too-many-requests'),
        AuthErrorCode.tooManyRequests,
      );
      expect(
        mapFirebaseAuthCode('network-request-failed'),
        AuthErrorCode.network,
      );
      expect(
        mapFirebaseAuthCode('user-disabled'),
        AuthErrorCode.accountUnavailable,
      );
    });

    test('unknown codes fall back to a generic message', () {
      expect(mapFirebaseAuthCode('internal-error'), AuthErrorCode.unknown);
      for (final code in AuthErrorCode.values) {
        expect(code.message, isNot(contains('firebase')));
        expect(code.message, isNot(contains('auth/')));
      }
    });
  });

  group('InitialAccountDocuments', () {
    const user = AuthUser(uid: 'uid-1', email: 'alex@uni.edu');
    final now = DateTime.utc(2026, 12, 8, 10);
    final docs = InitialAccountDocuments(
      user: user,
      fullName: 'Alex Rivera',
      now: now,
    );

    test('profile is valid, empty and not onboarded', () {
      final profile = StudentProfile.fromMap(uid: user.uid, map: docs.profile);
      expect(profile.fullName, 'Alex Rivera');
      expect(profile.email, 'alex@uni.edu');
      expect(profile.university, isNull);
      expect(profile.onboardingCompleted, isFalse);
      expect(profile.timeZone, defaultStudentTimeZone);
      expect(profile.createdAt, now);
      expect(docs.profile.containsKey('password'), isFalse);
    });

    test('settings are the documented defaults', () {
      expect(
        UserSettings.fromMap(map: docs.settings),
        UserSettings.defaults(updatedAt: now),
      );
    });

    test('planner state starts at revision 0 with no horizon', () {
      expect(docs.plannerState, {
        'planRevision': 0,
        'inputRevision': 0,
        'generatedFromInputRevision': 0,
        'horizonStart': null,
        'horizonEnd': null,
        'lastAcceptedAt': null,
      });
    });

    test('name resolution prefers the registered name', () {
      const named = AuthUser(uid: 'u', email: 'sam@x.io', displayName: 'Sam');
      expect(
        InitialAccountDocuments.resolveFullName(named, registeredName: 'Sam K'),
        'Sam K',
      );
      expect(InitialAccountDocuments.resolveFullName(named), 'Sam');
      expect(InitialAccountDocuments.resolveFullName(user), 'alex');
    });
  });
}
