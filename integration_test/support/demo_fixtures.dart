// SF-034 (SFP-38): synthetic students for device tests and demos.
//
// Test support only: `lib/` never imports it (test/app/firebase_setup_test.dart
// checks that), nothing runs unless a test calls it, and it refuses to work
// against anything but the local Firebase emulators.

library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:studyflow/core/services/firebase_environment.dart';
import 'package:studyflow/core/utils/clock.dart';
import 'package:studyflow/features/auth/data/firebase_auth_repository.dart';
import 'package:studyflow/features/calendar/data/firebase_availability_repository.dart';
import 'package:studyflow/features/calendar/data/firebase_class_repository.dart';
import 'package:studyflow/features/courses/data/firebase_course_repository.dart';
import 'package:studyflow/features/planner/data/firebase_planner_repository.dart';
import 'package:studyflow/features/profile/data/firebase_student_repository.dart';
import 'package:studyflow/features/scanner/data/scan_image_source.dart';
import 'package:studyflow/features/study_tracking/data/firebase_study_log_repository.dart';
import 'package:studyflow/features/tasks/data/firebase_task_repository.dart';
import 'package:studyflow/models/models.dart';

import 'emulator_fixture_batch.dart';

/// Password of every synthetic emulator account. It protects nothing.
const demoPassword = 'Password1';

typedef DemoStudent = ({String uid, String email, String fullName});

/// Creates and removes synthetic students through the real repositories.
final class DemoFixtures {
  DemoFixtures(
    FirebaseEnvironment environment, {
    required this.auth,
    required this.db,
    this.clock = const SystemClock(),
  }) {
    if (!environment.usesEmulator) {
      throw StateError('Demo fixtures only run on the local emulators.');
    }
  }

  final FirebaseAuth auth;
  final FirebaseFirestore db;
  final Clock clock;

  late final _accounts = FirebaseAuthRepository(auth: auth, firestore: db);

  static int _sequence = 0;

  /// A new address every time, so no run meets another run's data.
  static String uniqueEmail(String label) =>
      'demo-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}-$label'
      '@example.test';

  /// Registers a student whose records all name [label], and stays signed in.
  ///
  /// The records depend only on [label] and the clock: two courses (one
  /// archived), a weekly class, study time every day, three open tasks, one
  /// completed task, two study logs and an accepted plan.
  Future<DemoStudent> createPopulated(String label, {String? email}) async {
    final address = email ?? uniqueEmail(label.toLowerCase());
    final fullName = '$label Demo';
    final uid = (await _accounts.register(
      fullName: fullName,
      email: address,
      password: demoPassword,
    )).uid;
    final now = clock.now().toUtc();

    final students = FirebaseStudentRepository(
      firestore: db,
      uid: uid,
      clock: clock,
    );
    final profile = (await students.watchProfile().firstWhere(
      (profile) => profile != null,
    ))!;
    await students.updateProfile(
      profile.copyWith(
        university: '$label University (demo)',
        onboardingCompleted: true,
      ),
    );

    final courses = FirebaseCourseRepository(db, clock, uid: uid);
    for (final (id, name, code, color) in [
      ('course-1', '$label Mobile Programming', 'CSC422', '#635BDB'),
      ('course-2', '$label Past Course', 'CSC101', '#2E7D6B'),
    ]) {
      await courses.add(
        Course(
          id: id,
          name: name,
          code: code,
          difficulty: CourseDifficulty.medium,
          color: color,
          isArchived: false,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    await courses.archive('course-2');

    await FirebaseAvailabilityRepository(
      firestore: db,
      uid: uid,
      clock: clock,
    ).updateWeekly(
      StudyAvailability(
        days: {
          for (var day = 1; day <= 7; day++) day: [MinuteRange(1020, 1260)],
        },
        updatedAt: now,
      ),
    );
    await FirebaseClassRepository(firestore: db, uid: uid, clock: clock).add(
      TimetableClass(
        id: 'class-1',
        courseId: 'course-1',
        type: TimetableClassType.lecture,
        dayOfWeek: now.weekday,
        startMinute: 600,
        endMinute: 690,
        location: '$label Hall',
        createdAt: now,
        updatedAt: now,
      ),
    );

    final tasks = FirebaseTaskRepository(db, clock, uid: uid);
    for (final (id, title, type, days, minutes) in [
      ('task-1', '$label project', AcademicTaskType.project, 6, 180),
      ('task-2', '$label assignment', AcademicTaskType.assignment, 3, 90),
      ('task-3', '$label quiz', AcademicTaskType.quiz, 5, 60),
      ('task-4', '$label finished task', AcademicTaskType.assignment, 2, 30),
    ]) {
      await tasks.add(
        AcademicTask(
          id: id,
          courseId: 'course-1',
          title: title,
          type: type,
          deadline: now.add(Duration(days: days)),
          priority: AcademicTaskPriority.high,
          estimatedMinutes: minutes,
          remainingMinutes: minutes,
          status: AcademicTaskStatus.pending,
          source: AcademicTaskSource.manual,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    await tasks.complete('task-4');

    final logs = FirebaseStudyLogRepository(db, clock, uid: uid);
    for (final (id, daysAgo, minutes) in [('log-1', 1, 45), ('log-2', 0, 30)]) {
      await logs.recordStudySession(
        StudyLog(
          id: id,
          taskId: 'task-1',
          courseId: 'course-1',
          studiedAt: now.subtract(Duration(days: daysAgo, minutes: 1)),
          actualMinutes: minutes,
          method: StudyLogMethod.manual,
          createdAt: now,
        ),
      );
    }

    final planner = FirebasePlannerRepository(
      firestore: db,
      uid: uid,
      clock: clock,
    );
    await planner.acceptPlan(await planner.generateProposal());
    return (uid: uid, email: address, fullName: fullName);
  }

  /// Removes one student this class created: their records and their sign-in.
  ///
  /// Test-only emulator cleanup removes protected documents. The synthetic
  /// profile stays until the emulator stops. Nobody else's data is touched.
  Future<void> delete(DemoStudent student) async {
    if (auth.currentUser?.uid != student.uid) {
      await auth.signInWithEmailAndPassword(
        email: student.email,
        password: demoPassword,
      );
    }
    final user = db.collection('users').doc(student.uid);
    for (final name in [
      'courses',
      'tasks',
      'classes',
      'availability',
      'availabilityOverrides',
      'studySessions',
      'studyLogs',
      'settings',
      'plannerState',
    ]) {
      for (final document in (await user.collection(name).get()).docs) {
        await deleteFixture(document.reference);
      }
    }
    await auth.currentUser!.delete();
  }
}

/// Stands in for the system photo picker: hands over a drawn announcement the
/// way `image_picker` does. ML Kit then reads it for real.
final class SyntheticGallery implements ScanImageSource {
  const SyntheticGallery(this.announcement);

  final String announcement;

  @override
  Future<String?> pick(ScanImageOrigin origin) async {
    final file = File(
      '${Directory.systemTemp.parent.path}/cache/'
      '3f2504e0-4f89-41d3-9a0c-0305e82c3338/notice.png',
    );
    await file.parent.create(recursive: true);
    await file.writeAsBytes(await _draw(announcement));
    return file.path;
  }

  @override
  Future<String?> recoverLost() async => null;

  static Future<List<int>> _draw(String text) async {
    const size = ui.Size(1400, 700);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..drawRect(
        ui.Offset.zero & size,
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
    final paragraph =
        (ui.ParagraphBuilder(ui.ParagraphStyle(fontSize: 56, height: 1.6))
              ..pushStyle(ui.TextStyle(color: const ui.Color(0xFF000000)))
              ..addText(text))
            .build()
          ..layout(ui.ParagraphConstraints(width: size.width - 80));
    canvas.drawParagraph(paragraph, const ui.Offset(40, 60));
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      size.width.toInt(),
      size.height.toInt(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return data!.buffer.asUint8List();
  }
}
