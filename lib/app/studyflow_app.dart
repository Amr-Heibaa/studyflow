import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/theme_mode_provider.dart';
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
    return MaterialApp(
      title: 'StudyFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      home: const AuthGate(),
    );
  }
}
