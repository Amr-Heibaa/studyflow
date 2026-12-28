import 'package:studyflow/models/models.dart';

final createdAt = DateTime.utc(2026, 12, 1, 8);
final updatedAt = DateTime.utc(2026, 12, 1, 9);
final deadline = DateTime.utc(2026, 12, 10, 14, 30);

StudentProfile buildStudentProfile() => StudentProfile(
  uid: 'student-1',
  fullName: 'Test Student',
  email: 'student@example.com',
  university: 'MIU',
  timeZone: 'Africa/Cairo',
  onboardingCompleted: false,
  createdAt: createdAt,
  updatedAt: updatedAt,
);

Course buildCourse({
  String id = 'course-1',
  String name = 'Mobile Application Development',
  bool isArchived = false,
  DateTime? archivedAt,
}) => Course(
  id: id,
  name: name,
  code: 'TEST-101',
  instructor: 'Course Instructor',
  creditHours: 3,
  difficulty: CourseDifficulty.hard,
  color: '#635BDB',
  isArchived: isArchived,
  createdAt: createdAt,
  updatedAt: updatedAt,
  archivedAt: archivedAt,
);

AcademicTask buildAcademicTask({
  String id = 'task-1',
  DateTime? taskDeadline,
  AcademicTaskStatus status = AcademicTaskStatus.pending,
  DateTime? completedAt,
  DateTime? deletedAt,
}) => AcademicTask(
  id: id,
  courseId: 'course-1',
  title: 'Build the shared models',
  description: 'Implement the SFP-7 contracts.',
  type: AcademicTaskType.project,
  deadline: taskDeadline ?? deadline,
  priority: AcademicTaskPriority.high,
  estimatedMinutes: 180,
  remainingMinutes: 180,
  status: status,
  source: AcademicTaskSource.manual,
  createdAt: createdAt,
  updatedAt: updatedAt,
  completedAt: completedAt,
  deletedAt: deletedAt,
);
