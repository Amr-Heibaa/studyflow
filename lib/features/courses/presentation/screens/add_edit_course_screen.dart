import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../models/academic_enums.dart';
import '../../../../models/course.dart';
import '../../data/course_repository_failure.dart';
import '../../domain/course_colors.dart';
import '../../domain/course_form_input.dart';
import '../../providers/course_providers.dart';
import '../widgets/course_color_contrast.dart';

class AddEditCourseScreen extends ConsumerStatefulWidget {
  const AddEditCourseScreen({super.key, this.course});

  final Course? course;

  @override
  ConsumerState<AddEditCourseScreen> createState() =>
      _AddEditCourseScreenState();
}

class _AddEditCourseScreenState extends ConsumerState<AddEditCourseScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _codeController;
  late final TextEditingController _instructorController;
  late final TextEditingController _creditHoursController;
  late final String _courseId;
  late CourseDifficulty _difficulty;
  late String _color;
  Map<String, String> _errors = const {};

  bool get _isEditing => widget.course != null;

  // Fills the form with initial course values.
  @override
  void initState() {
    super.initState();
    final course = widget.course;
    _courseId = course?.id ?? ref.read(courseIdGeneratorProvider)();
    _nameController = TextEditingController(text: course?.name);
    _codeController = TextEditingController(text: course?.code);
    _instructorController = TextEditingController(text: course?.instructor);
    _creditHoursController = TextEditingController(
      text: course?.creditHours?.toString(),
    );
    _difficulty = course?.difficulty ?? CourseDifficulty.medium;
    _color = course?.color ?? courseColorOptions.first.hex;
  }

  // Releases the form controllers.
  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _instructorController.dispose();
    _creditHoursController.dispose();
    super.dispose();
  }

  // Builds the add or edit course form.
  @override
  Widget build(BuildContext context) {
    final action = ref.watch(courseControllerProvider);
    final saving = action.isLoading;
    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit course' : 'Add course')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          StudyFlowSpacing.screenPadding,
          StudyFlowSpacing.sm,
          StudyFlowSpacing.screenPadding,
          StudyFlowSpacing.xxl,
        ),
        children: [
          TextField(
            key: const Key('courseNameField'),
            controller: _nameController,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Course name',
              hintText: 'e.g. Operating Systems',
              errorText: _errors['name'],
            ),
            onChanged: (_) {
              _clearFieldError('name');
              if (!_errors.containsKey('name')) setState(() {});
            },
          ),
          const SizedBox(height: StudyFlowSpacing.lg),
          TextField(
            key: const Key('courseCodeField'),
            controller: _codeController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Course code (optional)',
              hintText: 'e.g. CSC430',
            ),
          ),
          const SizedBox(height: StudyFlowSpacing.lg),
          TextField(
            key: const Key('courseInstructorField'),
            controller: _instructorController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Instructor (optional)',
              hintText: 'e.g. Dr. Maya Chen',
            ),
          ),
          const SizedBox(height: StudyFlowSpacing.lg),
          TextField(
            key: const Key('courseCreditHoursField'),
            controller: _creditHoursController,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Credit hours (optional)',
              hintText: 'e.g. 3',
              errorText: _errors['creditHours'],
            ),
            onChanged: (_) => _clearFieldError('creditHours'),
          ),
          const SizedBox(height: StudyFlowSpacing.xl),
          Text(
            'Difficulty level',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: StudyFlowSpacing.sm),
          SegmentedButton<CourseDifficulty>(
            segments: const [
              ButtonSegment(value: CourseDifficulty.easy, label: Text('Easy')),
              ButtonSegment(
                value: CourseDifficulty.medium,
                label: Text('Medium'),
              ),
              ButtonSegment(value: CourseDifficulty.hard, label: Text('Hard')),
            ],
            selected: {_difficulty},
            onSelectionChanged: saving
                ? null
                : (selection) => setState(() => _difficulty = selection.single),
          ),
          const SizedBox(height: StudyFlowSpacing.xs),
          Text(
            'Difficulty contributes to study-plan priority.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: StudyFlowSpacing.xl),
          Text('Course color', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: StudyFlowSpacing.sm),
          Wrap(
            spacing: StudyFlowSpacing.sm,
            runSpacing: StudyFlowSpacing.sm,
            children: [
              for (final option in courseColorOptions)
                _ColorChoice(
                  label: option.label,
                  hex: option.hex,
                  selected: _color == option.hex,
                  onSelected: saving
                      ? null
                      : () => setState(() => _color = option.hex),
                ),
            ],
          ),
          if (_errors['color'] case final error?) ...[
            const SizedBox(height: StudyFlowSpacing.xs),
            Text(
              error,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: StudyFlowSpacing.xl),
          _CoursePreview(name: _nameController.text, color: _color),
          const SizedBox(height: StudyFlowSpacing.sm),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            StudyFlowSpacing.screenPadding,
            StudyFlowSpacing.md,
            StudyFlowSpacing.screenPadding,
            StudyFlowSpacing.lg,
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: saving ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: StudyFlowSpacing.md),
              Expanded(
                child: FilledButton(
                  key: const Key('courseSaveButton'),
                  onPressed: saving ? null : _save,
                  child: saving
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(_isEditing ? 'Save changes' : 'Add course'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Collects the current form values.
  CourseFormInput _input() => CourseFormInput(
    name: _nameController.text,
    code: _codeController.text,
    instructor: _instructorController.text,
    creditHours: _creditHoursController.text,
    difficulty: _difficulty,
    color: _color,
  );

  // Validates and saves the course.
  Future<void> _save() async {
    final input = _input();
    final errors = input.validate();
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      return;
    }

    final controller = ref.read(courseControllerProvider.notifier);
    final result = widget.course == null
        ? await controller.add(input, courseId: _courseId)
        : await controller.update(widget.course!, input);
    if (!mounted) return;
    if (result.isSuccess) {
      Navigator.of(context).pop(true);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(courseErrorMessage(result.failure!))),
    );
  }

  // Clears the error for an edited field.
  void _clearFieldError(String field) {
    if (!_errors.containsKey(field)) return;
    setState(() => _errors = Map.of(_errors)..remove(field));
  }
}

class _ColorChoice extends StatelessWidget {
  const _ColorChoice({
    required this.label,
    required this.hex,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final String hex;
  final bool selected;
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: '$label course color',
    child: InkWell(
      onTap: onSelected,
      borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
      child: Container(
        width: kStudyFlowMinTapTarget,
        height: kStudyFlowMinTapTarget,
        decoration: BoxDecoration(
          color: courseColorFromHex(hex),
          borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.onSurface
                : Colors.transparent,
            width: 3,
          ),
        ),
        child: selected
            ? Icon(
                Icons.check,
                color: courseColorForeground(courseColorFromHex(hex)),
              )
            : null,
      ),
    ),
  );
}

class _CoursePreview extends StatelessWidget {
  const _CoursePreview({required this.name, required this.color});

  final String name;
  final String color;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: courseColorFromHex(color),
              borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
            ),
            child: Icon(
              Icons.menu_book,
              color: courseColorForeground(courseColorFromHex(color)),
            ),
          ),
          const SizedBox(width: StudyFlowSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.trim().isEmpty ? 'Course name' : name.trim(),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  'Preview of course card',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
