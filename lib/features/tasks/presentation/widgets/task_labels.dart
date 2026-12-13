import '../../../../models/academic_enums.dart';

String taskTypeLabel(AcademicTaskType value) => switch (value) {
  AcademicTaskType.assignment => 'Assignment',
  AcademicTaskType.quiz => 'Quiz',
  AcademicTaskType.exam => 'Exam',
  AcademicTaskType.project => 'Project',
  AcademicTaskType.revision => 'Revision',
  AcademicTaskType.other => 'Other',
};

String taskPriorityLabel(AcademicTaskPriority value) => switch (value) {
  AcademicTaskPriority.low => 'Low',
  AcademicTaskPriority.medium => 'Medium',
  AcademicTaskPriority.high => 'High',
};

String taskStatusLabel(AcademicTaskStatus value) => switch (value) {
  AcademicTaskStatus.pending => 'Pending',
  AcademicTaskStatus.inProgress => 'In progress',
  AcademicTaskStatus.completed => 'Completed',
};
