import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../domain/task_draft.dart';
import '../../providers/task_draft_providers.dart';
import '../../providers/task_providers.dart';

/// The add/edit form of S27. It closes itself once the draft is stored.
class TaskDraftFormScreen extends ConsumerStatefulWidget {
  const TaskDraftFormScreen({super.key, this.draft});

  /// The draft to edit, or null for a new one.
  final TaskDraft? draft;

  @override
  ConsumerState<TaskDraftFormScreen> createState() =>
      _TaskDraftFormScreenState();
}

class _TaskDraftFormScreenState extends ConsumerState<TaskDraftFormScreen> {
  late final _title = TextEditingController(text: widget.draft?.title);
  late final _notes = TextEditingController(text: widget.draft?.notes);

  /// Fixed for this form, so a repeated save cannot store two drafts.
  late final String _id =
      widget.draft?.id ?? ref.read(taskIdGeneratorProvider)();
  String? _titleError;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final saving = ref.watch(taskDraftControllerProvider).isLoading;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.draft == null ? 'Add draft' : 'Edit draft'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          StudyFlowSpacing.screenPadding,
          StudyFlowSpacing.sm,
          StudyFlowSpacing.screenPadding,
          StudyFlowSpacing.xxl,
        ),
        children: [
          TextField(
            key: const Key('draftTitleField'),
            controller: _title,
            enabled: !saving,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Draft title',
              errorText: _titleError,
            ),
          ),
          const SizedBox(height: StudyFlowSpacing.md),
          TextField(
            key: const Key('draftNotesField'),
            controller: _notes,
            enabled: !saving,
            minLines: 3,
            maxLines: 8,
            // Android cannot read back a row of more than about 2 MB.
            maxLength: 10000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Notes (optional)',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: StudyFlowSpacing.xl),
          FilledButton(
            key: const Key('draftSaveButton'),
            onPressed: saving ? null : _save,
            child: Text(saving ? 'Saving…' : 'Save draft'),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final missing = _title.text.trim().isEmpty;
    setState(() => _titleError = missing ? 'Draft title is required.' : null);
    if (missing) return;
    // Back during the save closes the form, not the save: its result is still
    // shown, and only this form is closed.
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final route = ModalRoute.of(context)!;
    final controller = ref.read(taskDraftControllerProvider.notifier);
    final draft = widget.draft;
    final failure = draft == null
        ? await controller.add(id: _id, title: _title.text, notes: _notes.text)
        : await controller.edit(draft, title: _title.text, notes: _notes.text);
    // The messenger ends with the session, so another account sees nothing.
    if (!messenger.mounted) return;
    if (failure == null && route.isCurrent) navigator.pop();
    messenger.showSnackBar(
      SnackBar(content: Text(failure?.message ?? 'Draft saved.')),
    );
  }
}
