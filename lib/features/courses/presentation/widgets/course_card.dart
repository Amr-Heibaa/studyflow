import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../models/academic_enums.dart';
import '../../../../models/course.dart';
import 'course_color_contrast.dart';

enum CourseCardAction { edit, archive }

class CourseCard extends StatelessWidget {
  const CourseCard({
    super.key,
    required this.course,
    required this.onTap,
    required this.onEdit,
    required this.onArchive,
  });

  final Course course;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onArchive;

  // Displays the course and its available actions.
  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final details = <String>[];
    if (course.code case final code?) details.add(code);
    if (course.instructor case final instructor?) details.add(instructor);
    if (course.creditHours case final hours?) {
      details.add('$hours credit ${hours == 1 ? 'hour' : 'hours'}');
    }
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
          child: Row(
            children: [
              CourseInitials(course: course),
              const SizedBox(width: StudyFlowSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.name,
                      style: textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (details.isNotEmpty) ...[
                      const SizedBox(height: StudyFlowSpacing.xs),
                      Text(
                        details.join(' · '),
                        style: textTheme.bodySmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: StudyFlowSpacing.sm),
                    _DifficultyChip(difficulty: course.difficulty),
                  ],
                ),
              ),
              PopupMenuButton<CourseCardAction>(
                tooltip: 'Course actions',
                onSelected: (action) {
                  switch (action) {
                    case CourseCardAction.edit:
                      onEdit();
                    case CourseCardAction.archive:
                      onArchive();
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: CourseCardAction.edit,
                    child: ListTile(
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Edit'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: CourseCardAction.archive,
                    child: ListTile(
                      leading: Icon(Icons.archive_outlined),
                      title: Text('Archive'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ArchivedCourseCard extends StatelessWidget {
  const ArchivedCourseCard({
    super.key,
    required this.course,
    required this.onTap,
    required this.onRestore,
    required this.isRestoring,
  });

  final Course course;
  final VoidCallback onTap;
  final VoidCallback onRestore;
  final bool isRestoring;

  @override
  Widget build(BuildContext context) {
    final details = <String>[];
    if (course.code case final code?) details.add(code);
    if (course.instructor case final instructor?) details.add(instructor);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isRestoring ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CourseInitials(course: course),
                  const SizedBox(width: StudyFlowSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          course.name,
                          style: Theme.of(context).textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (details.isNotEmpty)
                          Text(
                            details.join(' · '),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: StudyFlowSpacing.md),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.tonalIcon(
                  onPressed: isRestoring ? null : onRestore,
                  icon: const Icon(Icons.restore),
                  label: const Text('Restore'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The course's colour with its initials (S06, S07, S09).
class CourseInitials extends StatelessWidget {
  const CourseInitials({super.key, required this.course});

  final Course course;

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    height: 48,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: courseColorFromHex(course.color),
      borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
    ),
    child: Text(
      _initials(course.name),
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
        color: courseColorForeground(courseColorFromHex(course.color)),
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _DifficultyChip extends StatelessWidget {
  const _DifficultyChip({required this.difficulty});

  final CourseDifficulty difficulty;

  @override
  Widget build(BuildContext context) => Chip(
    visualDensity: VisualDensity.compact,
    label: Text(courseDifficultyLabel(difficulty)),
  );
}

String courseDifficultyLabel(CourseDifficulty difficulty) =>
    switch (difficulty) {
      CourseDifficulty.easy => 'Easy',
      CourseDifficulty.medium => 'Medium',
      CourseDifficulty.hard => 'Hard',
    };

// Builds initials from the course name.
String _initials(String name) {
  final words = name.trim().split(RegExp(r'\s+'));
  if (words.isEmpty || words.first.isEmpty) return '?';
  return words.take(2).map((word) => word[0].toUpperCase()).join();
}
