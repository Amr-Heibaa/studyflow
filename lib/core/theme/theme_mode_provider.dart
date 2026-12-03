import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Current theme mode (light / dark / system). Defaults to [ThemeMode.system].
///
/// SF-007 keeps it in memory only. SF-023 (settings) persists the student's
/// choice and calls `ref.read(themeModeProvider.notifier).setMode(...)`, or
/// overrides this provider; no other code should change it.
final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  void setMode(ThemeMode mode) => state = mode;
}
