import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../features/auth/providers/auth_providers.dart';
import '../features/notifications/providers/reminder_providers.dart';
import '../features/settings/providers/theme_providers.dart';
import 'auth_gate.dart';

/// The root of the app: theme and first screen.
class StudyFlowApp extends ConsumerWidget {
  const StudyFlowApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(reminderSyncProvider);
    return MaterialApp(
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
