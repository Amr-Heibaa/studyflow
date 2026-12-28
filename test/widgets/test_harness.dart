import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/services/local_notifications.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/utils/time_zone_converter.dart';
import 'package:studyflow/features/auth/data/auth_repository.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/profile/data/student_repository.dart';
import 'package:studyflow/features/profile/providers/profile_providers.dart';
import 'package:studyflow/models/student_profile.dart';

import '../auth/fake_auth_repository.dart';
import '../models/fake_repositories.dart';
import '../notifications/fake_local_notifications.dart';

/// Pumps the full app with optional provider overrides. Authentication uses
/// [auth] (default: a signed-out [FakeAuthRepository]), never Firebase.
///
/// Each signed-in account gets a profile repository from [profiles] (keyed
/// by UID; an in-memory [FakeStudentRepository] is created on first use) whose `onboardingCompleted` is
/// [setupCompleted], so the gate's first-time-setup branch (SF-010) runs
/// without Firestore.
Future<void> pumpStudyFlowApp(
  WidgetTester tester, {
  List<Override> overrides = const [],
  AuthRepository? auth,
  bool setupCompleted = true,
  Map<String, StudentRepository>? profiles,
}) async {
  TimeZoneBootstrap.initialize();
  final byUid = profiles ?? <String, StudentRepository>{};
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth ?? FakeAuthRepository()),
        localNotificationsProvider.overrideWithValue(FakeLocalNotifications()),
        studentRepositoryProvider.overrideWith((ref) {
          final uid = ref.watch(currentUidProvider);
          if (uid == null) throw StateError('No signed-in student.');
          return byUid.putIfAbsent(uid, () {
            final email = ref.read(authStateProvider).value?.email;
            final now = DateTime.utc(2026, 12, 10);
            return FakeStudentRepository(
              seed: StudentProfile(
                uid: uid,
                fullName: 'Test Student',
                email: email ?? '$uid@example.test',
                timeZone: 'Africa/Cairo',
                onboardingCompleted: setupCompleted,
                createdAt: now,
                updatedAt: now,
              ),
            );
          });
        }),
        ...overrides,
      ],
      child: const StudyFlowApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Pumps a single widget inside the StudyFlow theme.
Future<void> pumpThemed(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.light
          ? AppTheme.light()
          : AppTheme.dark(),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}
