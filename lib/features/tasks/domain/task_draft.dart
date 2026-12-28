import '../../../models/model_validation_exception.dart';

/// A quick note about a possible task, stored only on this phone (SFP-62).
///
/// It is not an `AcademicTask`: no course, deadline or workload, and the
/// planner never sees it.
final class TaskDraft {
  factory TaskDraft({
    required String id,
    required String title,
    String? notes,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) {
    final cleanTitle = title.trim();
    final cleanNotes = notes?.trim() ?? '';
    final errors = [
      if (id.trim().isEmpty) 'id is required',
      if (cleanTitle.isEmpty) 'title is required',
    ];
    if (errors.isNotEmpty) throw ModelValidationException('TaskDraft', errors);
    return TaskDraft._(
      id: id,
      title: cleanTitle,
      notes: cleanNotes.isEmpty ? null : cleanNotes,
      createdAt: createdAt.toUtc(),
      updatedAt: updatedAt.toUtc(),
    );
  }

  const TaskDraft._({
    required this.id,
    required this.title,
    required this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
}
