import 'package:material_ui/material_ui.dart';

import '../theme/studyflow_tokens.dart';

/// Shared loading / empty / error views (SF-007).
///
/// Every data screen must handle loading, empty and error states with these
/// widgets instead of re-styling its own. Typical use with Riverpod:
///
/// ```dart
/// ref.watch(coursesProvider).when(
///   loading: () => const LoadingView(),
///   error: (e, _) => ErrorView(
///     message: 'Could not load courses.',
///     onRetry: () => ref.invalidate(coursesProvider),
///   ),
///   data: (courses) => courses.isEmpty
///       ? const EmptyStateView(
///           icon: Icons.menu_book_outlined,
///           title: 'No courses yet',
///           message: 'Add your first course to get started.',
///         )
///       : CourseList(courses),
/// );
/// ```

/// Centered progress indicator with an optional label.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.label});

  /// Optional text under the spinner, e.g. "Loading courses…".
  final String? label;

  @override
  Widget build(BuildContext context) {
    final text = label;
    return Center(
      child: Semantics(
        label: text ?? 'Loading',
        liveRegion: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            if (text != null) ...[
              const SizedBox(height: StudyFlowSpacing.md),
              Text(
                text,
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Friendly empty state: icon, title, message and an optional action.
///
/// New accounts start empty, so this is the normal first-run view.
class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  }) : assert(
         (actionLabel == null) == (onAction == null),
         'actionLabel and onAction must be provided together',
       );

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return _MessageLayout(
      icon: icon,
      iconColor: Theme.of(context).colorScheme.primary,
      title: title,
      message: message,
      action: actionLabel == null
          ? null
          : FilledButton(onPressed: onAction, child: Text(actionLabel!)),
    );
  }
}

/// Error state with an optional retry button. Show a short, human message —
/// never raw exception text or stack traces.
class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    this.title = 'Something went wrong',
    required this.message,
    this.onRetry,
    this.retryLabel = 'Try again',
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    return _MessageLayout(
      icon: Icons.error_outline,
      iconColor: Theme.of(context).colorScheme.error,
      title: title,
      message: message,
      action: onRetry == null
          ? null
          : OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(retryLabel),
            ),
    );
  }
}

class _MessageLayout extends StatelessWidget {
  const _MessageLayout({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.message,
    required this.action,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final body = message;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(StudyFlowSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(child: Icon(icon, size: 48, color: iconColor)),
              const SizedBox(height: StudyFlowSpacing.lg),
              Text(
                title,
                style: textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              if (body != null) ...[
                const SizedBox(height: StudyFlowSpacing.sm),
                Text(
                  body,
                  style: textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: StudyFlowSpacing.xl),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
