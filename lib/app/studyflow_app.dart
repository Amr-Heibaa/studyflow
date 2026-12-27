import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../features/auth/providers/auth_providers.dart';
import '../features/notifications/providers/reminder_providers.dart';
import '../features/settings/providers/theme_providers.dart';
import 'auth_gate.dart';

/// Root widget of StudyFlow.
///
/// Entry-point contract (unchanged since SF-001): `main.dart` runs
/// `ProviderScope(child: StudyFlowApp())`. SF-002 adds Firebase initialisation
/// in `main.dart` before `runApp`; nothing here needs to change for that.
class StudyFlowApp extends ConsumerWidget {
  const StudyFlowApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Here and not in a screen: a screen covered by another one is paused.
    ref.watch(reminderSyncProvider);
    return MaterialApp(
      // A new navigator per account (SFP-48): screens, dialogs and form input
      // opened by one student never stay above the login or another account.
      key: ValueKey(ref.watch(currentUidProvider)),
      title: 'StudyFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      home: const AuthGate(),
    );
  }
}
