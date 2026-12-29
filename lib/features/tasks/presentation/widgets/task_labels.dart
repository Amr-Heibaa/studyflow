import '../../../../models/academic_enums.dart';

// Returns the display label for a task type.
String taskTypeLabel(AcademicTaskType value) => switch (value) {
  AcademicTaskType.assignment => 'Assignment',
  AcademicTaskType.quiz => 'Quiz',
  AcademicTaskType.exam => 'Exam',
  AcademicTaskType.project => 'Project',
  AcademicTaskType.revision => 'Revision',
  AcademicTaskType.other => 'Other',
};

// Returns the display label for a priority.
String taskPriorityLabel(AcademicTaskPriority value) => switch (value) {
  AcademicTaskPriority.low => 'Low',
  AcademicTaskPriority.medium => 'Medium',
  AcademicTaskPriority.high => 'High',
};

// Returns the display label for a task status.
String taskStatusLabel(AcademicTaskStatus value) => switch (value) {
  AcademicTaskStatus.pending => 'Pending',
  AcademicTaskStatus.inProgress => 'In progress',
  AcademicTaskStatus.completed => 'Completed',
};
