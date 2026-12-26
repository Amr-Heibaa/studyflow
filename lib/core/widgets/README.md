# core/widgets — shared UI components (SF-007)

Reuse these instead of writing your own. Import the barrel:

```dart
import 'package:studyflow/core/widgets/widgets.dart';
```

| Widget / function | Use for | Example |
|---|---|---|
| `LoadingView({label})` | Any async load (provider `loading:` branch) | `const LoadingView(label: 'Loading tasks…')` |
| `EmptyStateView({icon, title, message, actionLabel, onAction})` | Lists with no data. New accounts start empty, so this is the normal first run | `EmptyStateView(icon: Icons.checklist_outlined, title: 'No tasks yet', actionLabel: 'Add task', onAction: …)` |
| `ErrorView({title, message, onRetry})` | Provider `error:` branch. Short human message, never raw exception text | `ErrorView(message: 'Could not load courses.', onRetry: () => ref.invalidate(coursesOf))` |
| `showConfirmDialog(context, {title, message, confirmLabel, destructive})` → `Future<bool>` | Before archive, soft delete, discard. `true` only on confirm | `if (await showConfirmDialog(context, title: 'Archive course?', message: '…', confirmLabel: 'Archive')) …` |
| `MinuteChoiceGroup` | Choosing one of a few minute values (first-time setup S04, settings S25) | see `study_preferences_sheet.dart` |
| `PlaceholderBadge({label})` | Marks placeholder, simulated or demo content (`'DEMO DATA'`) | `const PlaceholderBadge(label: 'DEMO DATA')` |

Typical screen with Riverpod:

```dart
ref.watch(tasksProvider).when(
  loading: () => const LoadingView(),
  error: (e, _) => ErrorView(
    message: 'Could not load tasks.',
    onRetry: () => ref.invalidate(tasksOf),
  ),
  data: (tasks) => tasks.isEmpty
      ? const EmptyStateView(icon: Icons.checklist_outlined, title: 'No tasks yet')
      : TaskList(tasks),
);
```

## Theme rules
- Colours: `Theme.of(context).colorScheme` (primary, error, surface, onSurface, onSurfaceVariant …) and `context.studyFlowColors` (success / warning / urgent, their `…Tint` backgrounds and `on…Tint` text colours) from `core/theme/studyflow_colors.dart`. **Never hard-code hex values** in feature widgets.
- Text: `Theme.of(context).textTheme` (displaySmall 34, headlineSmall 24, titleLarge 20, titleMedium 16, bodyMedium 14, bodySmall 13, labelMedium 12).
- Spacing and radius: `StudyFlowSpacing` / `StudyFlowRadius` in `core/theme/studyflow_tokens.dart` (4-pt grid; screen padding 16, card padding 16, list gap 8; radii 10/12/16/24).
- Buttons and inputs already get radius 12 and a 48 dp minimum height from the theme. Do not override them per screen.
- Theme mode: `themeModeProvider` (`lib/features/settings/providers/theme_providers.dart`) follows the student's stored setting. Only the settings screen (S25) changes it.

## Adding a shared widget
A widget belongs here only if two or more features need it. Add it with a widget test in `test/widgets/`, export it from `widgets.dart`, and list it in the table above. Changes to existing shared widgets need the lead's review (SF-008).
