import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/widgets.dart';
import '../../../tasks/data/task_repository_failure.dart';
import '../../../tasks/providers/task_providers.dart';

/// Whether logging [minutes] uses up a task that had [remainingMinutes] left.
bool usesUpEstimate({required int? remainingMinutes, required int minutes}) =>
    remainingMinutes != null && minutes >= remainingMinutes;

/// The exhausted-estimate action (SF-028): after a log brought the task's
/// remaining estimate to 0, ask whether the work is done.
///
/// Logging never completes a task by itself (D-040); only "Mark complete"
/// here does, through the normal task completion. "Keep open" changes
/// nothing, so the student can raise the estimate later from the task.
/// The calling screen must watch [taskControllerProvider] so the save is
/// not disposed while it runs.
Future<void> offerToCompleteTask(
  BuildContext context,
  WidgetRef ref, {
  required String taskId,
}) async {
  final complete = await showConfirmDialog(
    context,
    title: 'Remaining estimate used up',
    message:
        'This task now has 0 min left. Mark it complete if you are done, or '
        'keep it open and raise its estimate later.',
    confirmLabel: 'Mark complete',
    cancelLabel: 'Keep open',
  );
  if (!complete || !context.mounted) return;
  // Bound to this account before the first await (D-044).
  final controller = ref.read(taskControllerProvider.notifier);
  final messenger = ScaffoldMessenger.of(context);
  final result = await controller.complete(taskId);
  final failure = result.failure;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          failure == null ? 'Task marked complete.' : taskErrorMessage(failure),
        ),
      ),
    );
}
