import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/theme/studyflow_colors.dart';
import 'package:studyflow/core/widgets/widgets.dart';

import 'test_harness.dart';

void main() {
  group('LoadingView', () {
    testWidgets('shows a spinner and optional label', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: LoadingView(label: 'Loading courses…')),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Loading courses…'), findsOneWidget);
    });
  });

  group('EmptyStateView', () {
    testWidgets('renders title, message and runs its action', (tester) async {
      var tapped = 0;
      await pumpThemed(
        tester,
        EmptyStateView(
          icon: Icons.menu_book_outlined,
          title: 'No courses yet',
          message: 'Add your first course.',
          actionLabel: 'Add course',
          onAction: () => tapped++,
        ),
      );
      expect(find.text('No courses yet'), findsOneWidget);
      expect(find.text('Add your first course.'), findsOneWidget);
      await tester.tap(find.text('Add course'));
      expect(tapped, 1);
    });

    testWidgets('has no button without an action', (tester) async {
      await pumpThemed(
        tester,
        const EmptyStateView(icon: Icons.inbox, title: 'Nothing here'),
      );
      expect(find.byType(FilledButton), findsNothing);
    });
  });

  group('ErrorView', () {
    testWidgets('shows message and retry calls back', (tester) async {
      var retries = 0;
      await pumpThemed(
        tester,
        ErrorView(message: 'Could not load tasks.', onRetry: () => retries++),
      );
      expect(find.text('Something went wrong'), findsOneWidget);
      expect(find.text('Could not load tasks.'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      expect(retries, 1);
    });

    testWidgets('uses the theme error colour for its icon', (tester) async {
      await pumpThemed(tester, const ErrorView(message: 'x'));
      final icon = tester.widget<Icon>(find.byIcon(Icons.error_outline));
      expect(icon.color, AppTheme.light().colorScheme.error);
    });
  });

  group('showConfirmDialog', () {
    Future<void> open(WidgetTester tester, {bool destructive = false}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showConfirmDialog(
                  context,
                  title: 'Archive course?',
                  message: 'History is kept.',
                  confirmLabel: 'Archive',
                  destructive: destructive,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Archive course?'), findsOneWidget);
    }

    testWidgets('returns the chosen value', (tester) async {
      final results = <bool>[];
      Future<void> run(String button) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async => results.add(
                    await showConfirmDialog(
                      context,
                      title: 'Delete task?',
                      message: 'It moves to deleted history.',
                      confirmLabel: 'Delete',
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        if (button == 'outside') {
          await tester.tapAt(const Offset(5, 5));
        } else {
          await tester.tap(find.text(button));
        }
        await tester.pumpAndSettle();
      }

      await run('Delete');
      await run('Cancel');
      await run('outside');
      expect(results, [true, false, false]);
    });

    testWidgets('destructive confirm button uses the error colour', (
      tester,
    ) async {
      await open(tester, destructive: true);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(
        button.style!.backgroundColor!.resolve({}),
        AppTheme.light().colorScheme.error,
      );
    });
  });

  group('PlaceholderBadge', () {
    testWidgets('uses semantic warning tint colours', (tester) async {
      await pumpThemed(tester, const PlaceholderBadge(label: 'DEMO DATA'));
      final text = tester.widget<Text>(find.text('DEMO DATA'));
      expect(text.style!.color, StudyFlowColors.light.onWarningTint);
    });
  });
}
