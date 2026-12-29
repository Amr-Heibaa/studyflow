import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../data/task_draft_failure.dart';
import '../../domain/task_draft.dart';
import '../../providers/task_draft_providers.dart';
import 'task_draft_form_screen.dart';

/// The list of drafts.
class TaskDraftsScreen extends ConsumerWidget {
  const TaskDraftsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drafts = ref.watch(taskDraftsProvider);
    final saving = ref.watch(taskDraftControllerProvider).isLoading;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Drafts'),
        actions: [
          IconButton.filledTonal(
            tooltip: 'Add draft',
            onPressed: () => _openForm(context),
            icon: const Icon(Icons.add),
          ),
          const SizedBox(width: StudyFlowSpacing.sm),
        ],
      ),
      body: drafts.when(
        loading: () => const LoadingView(label: 'Loading drafts…'),
        error: (error, _) => ErrorView(
          message: error is TaskDraftFailure
              ? error.message
              : 'Could not load your drafts. Please try again.',
          onRetry: () => ref.invalidate(taskDraftsOf),
        ),
        data: (items) => items.isEmpty
            ? EmptyStateView(
                icon: Icons.edit_note,
                title: 'No drafts yet',
                message: 'Write down an idea now and add it as a task later. Drafts stay on this phone.',
                actionLabel: 'Write a draft',
                onAction: () => _openForm(context),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
                itemCount: items.length + 1,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: StudyFlowSpacing.listGap),
                itemBuilder: (context, index) => index == 0
                    ? Text(
                        'Drafts stay on this phone.',
                        style: Theme.of(context).textTheme.bodySmall,
                      )
                    : _DraftCard(
                        draft: items[index - 1],
                        onTap: () => _openForm(context, items[index - 1]),
                        onDelete: saving
                            ? null
                            : () => _delete(context, ref, items[index - 1]),
                      ),
              ),
      ),
    );
  }

  /// Opens the add or edit form.
  static Future<void> _openForm(BuildContext context, [TaskDraft? draft]) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TaskDraftFormScreen(draft: draft),
        ),
      );

  /// Asks first, then deletes the draft.
  static Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    TaskDraft draft,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete this draft?',
      message: '"${draft.title}" is removed from this phone for good.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final failure = await ref
        .read(taskDraftControllerProvider.notifier)
        .delete(draft.id);
    if (!messenger.mounted) return;
    messenger.showSnackBar(
      SnackBar(content: Text(failure?.message ?? 'Draft deleted.')),
    );
  }
}

/// One draft in the list.
class _DraftCard extends StatelessWidget {
  const _DraftCard({
    required this.draft,
    required this.onTap,
    required this.onDelete,
  });

  final TaskDraft draft;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(StudyFlowSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      draft.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium,
                    ),
                    if (draft.notes case final notes?) ...[
                      const SizedBox(height: StudyFlowSpacing.xs),
                      Text(
                        notes,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Delete draft ${draft.title}',
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
