import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'double_tap_guard.dart';
import 'shell_destinations.dart';

/// The main screen with the five bottom tabs.
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final destinations = ref.watch(shellDestinationsProvider);
    final current = ref.watch(shellTabProvider);
    final index = destinations
        .indexWhere((d) => d.tab == current)
        .clamp(0, destinations.length - 1);

    return PopScope(
      canPop: current == ShellTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) ref.read(shellTabProvider.notifier).select(ShellTab.home);
      },
      child: Scaffold(
        body: DoubleTapGuard(
          page: destinations[index].tab,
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
