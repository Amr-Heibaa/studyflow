import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/studyflow_colors.dart';
import 'auth_gate.dart';
import 'shell_destinations.dart';

/// Signed-in tab shell: Material 3 [NavigationBar] + [IndexedStack].
///
/// [IndexedStack] keeps every tab's widget tree (scroll position, form input,
/// local state) alive while another tab is shown. On Android back, a non-Home
/// tab returns to Home before the app closes.
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final destinations = ref.watch(shellDestinationsProvider);
    final current = ref.watch(shellTabProvider);
    final index = destinations
        .indexWhere((d) => d.tab == current)
        .clamp(0, destinations.length - 1);
    final previewing = ref.watch(devPreviewSessionProvider);

    return PopScope(
      canPop: current == ShellTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(shellTabProvider.notifier).select(ShellTab.home);
      },
      child: Scaffold(
        body: Column(
          children: [
            if (previewing) const _DevPreviewBanner(),
            Expanded(
              child: IndexedStack(
                index: index,
                children: [
                  for (final d in destinations)
                    KeyedSubtree(
                      key: ValueKey(d.tab),
                      child: Builder(builder: d.builder),
                    ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) =>
              ref.read(shellTabProvider.notifier).select(destinations[i].tab),
          destinations: [
            for (final d in destinations)
              NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selectedIcon),
                label: d.label,
              ),
          ],
        ),
      ),
    );
  }
}

/// Visible reminder that the shell was opened without a real account.
class _DevPreviewBanner extends ConsumerWidget {
  const _DevPreviewBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Same semantic warning tint as PlaceholderBadge (not a ColorScheme
    // container, which would fall outside the approved palette).
    final colors = context.studyFlowColors;
    return Material(
      color: colors.warningTint,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
          child: Row(
            children: [
              Icon(Icons.developer_mode, size: 18, color: colors.onWarningTint),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Development preview · not signed in',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: colors.onWarningTint),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: colors.onWarningTint,
                ),
                onPressed: () =>
                    ref.read(devPreviewSessionProvider.notifier).exit(),
                child: const Text('Exit'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
