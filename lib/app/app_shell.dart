import 'dart:async';

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_destinations.dart';

/// Signed-in tab shell: Material 3 [NavigationBar] + [IndexedStack].
///
/// [IndexedStack] keeps every tab's widget tree (scroll position, form input,
/// local state) alive while another tab is shown. On Android back, a non-Home
/// tab returns to Home before the app closes. The shell is only built for a
/// signed-in student (`AuthGate`), and is torn down on logout, so no widget
/// state survives into another account.
///
/// Switching tabs pushes no route, so the second tap of a double tap on a
/// shortcut would press whatever the new tab shows there, for example
/// "Generate plan" (D-054). The page ignores touches for that short time.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  Timer? _justSwitched;

  @override
  void dispose() {
    _justSwitched?.cancel();
    super.dispose();
  }

  void _ignoreSecondTap() {
    _justSwitched?.cancel();
    setState(() {
      _justSwitched = Timer(
        kDoubleTapTimeout,
        () => setState(() => _justSwitched = null),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(shellTabProvider, (_, _) => _ignoreSecondTap());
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
        body: AbsorbPointer(
          absorbing: _justSwitched != null,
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
