// SF-010 (SFP-14): Profile (S24) opened from the app-bar avatar, driven by
// in-memory fakes. No Firebase.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/auth/presentation/screens/auth_flow_screen.dart';
import 'package:studyflow/features/profile/data/student_repository.dart';
import 'package:studyflow/features/profile/presentation/screens/profile_screen.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/models/student_profile.dart';

import '../auth/fake_auth_repository.dart';
import '../models/fake_repositories.dart';
import '../widgets/test_harness.dart';

const _student = AuthUser(uid: 'uid-p', email: 'mona@example.test');
final _created = DateTime.utc(2026, 12, 1);

StudentProfile _profile({String? university}) => StudentProfile(
  uid: _student.uid,
  fullName: 'Mona Adel',
  email: _student.email,
  university: university,
  timeZone: 'Africa/Cairo',
  onboardingCompleted: true,
  createdAt: _created,
  updatedAt: _created,
);

/// Delegates reads; every update fails (e.g. offline).
final class _FailingProfiles implements StudentRepository {
  _FailingProfiles(this._inner);

  final FakeStudentRepository _inner;

  @override
  Stream<StudentProfile?> watchProfile() => _inner.watchProfile();

  @override
  Future<void> updateProfile(StudentProfile profile) =>
      Future.error(StateError('offline'));
}

Future<FakeStudentRepository> _open(
  WidgetTester tester, {
  StudentRepository Function(FakeStudentRepository)? wrap,
  String? university,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  final fake = FakeStudentRepository(seed: _profile(university: university));
  await pumpStudyFlowApp(
    tester,
    auth: FakeAuthRepository(signedIn: _student),
    profiles: {_student.uid: wrap?.call(fake) ?? fake},
  );
  expect(find.text('MA'), findsWidgets, reason: 'avatar shows initials');
  await tester.tap(find.byKey(const Key('profileButton')).hitTestable());
  await tester.pumpAndSettle();
  expect(find.byType(ProfileScreen), findsOneWidget);
  return fake;
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows only the signed-in student\'s details', (tester) async {
    await _open(tester);
    expect(find.byKey(const Key('profileHeaderName')), findsOneWidget);
    expect(find.text('mona@example.test'), findsWidgets);
    expect(find.text('University not set'), findsWidgets);
    expect(find.text('Africa/Cairo'), findsOneWidget);
    expect(find.byKey(const Key('editProfile')), findsOneWidget);
  });

  testWidgets('edits name, university and time zone; email stays', (
    tester,
  ) async {
    final fake = await _open(tester);
    await _tap(tester, 'editProfile');
    final email = tester.widget<TextFormField>(
      find.byKey(const Key('profileEmail')),
    );
    expect(email.enabled, isFalse);

    await _enter(tester, 'profileName', ' ');
    await _enter(tester, 'profileTimeZone', 'Cairo');
    await _tap(tester, 'saveProfile');
    expect(find.text('Enter your full name.'), findsOneWidget);
    expect(find.text('Use a time zone like Africa/Cairo.'), findsOneWidget);
    expect(fake.value!.fullName, 'Mona Adel');

    await _enter(tester, 'profileName', ' Mona A. Adel ');
    await _enter(tester, 'profileUniversity', ' MIU ');
    await _enter(tester, 'profileTimeZone', 'Europe/London');
    await _tap(tester, 'saveProfile');

    expect(find.text('Profile updated'), findsOneWidget);
    expect(find.byKey(const Key('saveProfile')), findsNothing);
    final saved = fake.value!;
    expect(saved.fullName, 'Mona A. Adel');
    expect(saved.university, 'MIU');
    expect(saved.timeZone, 'Europe/London');
    expect(saved.email, 'mona@example.test');
    expect(saved.onboardingCompleted, isTrue);
    expect(find.text('Europe/London'), findsOneWidget);
  });

  testWidgets('a time zone that does not exist is not saved', (tester) async {
    final fake = await _open(tester);
    await _tap(tester, 'editProfile');
    await _enter(tester, 'profileTimeZone', 'Africa/Cairoo');
    await _tap(tester, 'saveProfile');
    expect(
      find.text('Unknown time zone. Use one like Africa/Cairo.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('saveProfile')), findsOneWidget);
    expect(fake.value!.timeZone, 'Africa/Cairo');
  });

  testWidgets('clearing the university stores it as not set', (tester) async {
    final fake = await _open(tester, university: 'MIU');
    await _tap(tester, 'editProfile');
    await _enter(tester, 'profileUniversity', '   ');
    await _tap(tester, 'saveProfile');
    expect(fake.value!.university, isNull);
  });

  testWidgets('cancel discards edits', (tester) async {
    final fake = await _open(tester);
    await _tap(tester, 'editProfile');
    await _enter(tester, 'profileName', 'Someone Else');
    await _tap(tester, 'cancelProfile');
    expect(find.byKey(const Key('editProfile')), findsOneWidget);
    expect(fake.value!.fullName, 'Mona Adel');
  });

  testWidgets('a failed save shows a safe error and keeps the form', (
    tester,
  ) async {
    await _open(tester, wrap: _FailingProfiles.new);
    await _tap(tester, 'editProfile');
    await _enter(tester, 'profileName', 'Mona A. Adel');
    await _tap(tester, 'saveProfile');
    expect(find.byKey(const Key('profileError')), findsOneWidget);
    expect(find.text(profileErrorMessage), findsOneWidget);
    expect(find.byKey(const Key('saveProfile')), findsOneWidget);
  });

  testWidgets('log out from Profile returns to login with no screen left '
      'above it', (tester) async {
    await _open(tester);
    await _tap(tester, 'profileLogout');
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();
    expect(find.byType(AuthFlowScreen), findsOneWidget);
    expect(find.byType(ProfileScreen), findsNothing);
  });
}
