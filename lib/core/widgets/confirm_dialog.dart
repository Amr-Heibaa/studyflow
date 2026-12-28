import 'package:material_ui/material_ui.dart';

/// Shows the shared confirmation dialog and returns `true` only when the
/// student confirms. Dismissing (back button, tap outside, Cancel) returns
/// `false`.
///
/// Use it before archive / soft-delete / discard actions:
///
/// ```dart
/// final ok = await showConfirmDialog(
///   context,
///   title: 'Archive course?',
///   message: 'Its tasks and history stay available in Archived courses.',
///   confirmLabel: 'Archive',
/// );
/// if (ok) await ref.read(courseControllerProvider.notifier).archive(id);
/// ```
///
/// Set [destructive] for irreversible-looking actions (red confirm button).
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => ConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
    ),
  );
  return result ?? false;
}

/// The dialog widget behind [showConfirmDialog]. Prefer the function.
class ConfirmDialog extends StatelessWidget {
  const ConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    this.confirmLabel = 'Confirm',
    this.cancelLabel = 'Cancel',
    this.destructive = false,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      // A long message with large text.
      scrollable: true,
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: scheme.error,
                  foregroundColor: scheme.onError,
                )
              : null,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    );
  }
}
