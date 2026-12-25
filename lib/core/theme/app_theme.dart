import 'package:material_ui/material_ui.dart';

import 'studyflow_colors.dart';
import 'studyflow_tokens.dart';

/// Central Material 3 light and dark themes for StudyFlow (SF-007).
///
/// Use `AppTheme.light()` / `AppTheme.dark()` only in `StudyFlowApp`; feature
/// code reads `Theme.of(context)` and `context.studyFlowColors`.
abstract final class AppTheme {
  /// Font family of the whole app.
  ///
  /// TEMPORARY DEVIATION (decision D-010, open delivery question D-P05): the
  /// approved design font is
  /// **Inter**, but SF-007 ships with the platform default font (Roboto on
  /// Android) so no font asset or package is added during parallel Sprint 0
  /// work. Integration point for Inter: set this to `'Inter'` once the font is
  /// bundled under `assets/fonts/` and declared in `pubspec.yaml` (or provided
  /// by an approved package). Nothing else needs to change.
  static const String? fontFamily = null;

  static ThemeData light() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: StudyFlowPalette.primary,
          brightness: Brightness.light,
        ).copyWith(
          primary: StudyFlowPalette.primary,
          onPrimary: Colors.white,
          tertiary: StudyFlowPalette.success,
          // Text-safe: the urgent fill reaches only 3.6:1 here (D-045).
          error: StudyFlowPalette.urgentText,
          surface: StudyFlowPalette.backgroundLight,
          onSurface: StudyFlowPalette.textPrimary,
          onSurfaceVariant: StudyFlowPalette.textSecondary,
          surfaceContainer: StudyFlowPalette.cardLight,
          surfaceContainerLow: StudyFlowPalette.cardLight,
        );
    return _build(scheme, StudyFlowColors.light);
  }

  static ThemeData dark() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: StudyFlowPalette.primary,
          brightness: Brightness.dark,
        ).copyWith(
          primary: StudyFlowPalette.primaryDark,
          tertiary: StudyFlowPalette.success,
          error: StudyFlowPalette.urgent,
          surface: StudyFlowPalette.surfaceDark,
          onSurface: StudyFlowPalette.textPrimaryDark,
          onSurfaceVariant: StudyFlowPalette.textSecondaryDark,
          surfaceContainer: StudyFlowPalette.cardDark,
          surfaceContainerLow: StudyFlowPalette.cardDark,
        );
    return _build(scheme, StudyFlowColors.dark);
  }

  /// Type scale from prototype V1.2 (size / weight).
  static TextTheme _textTheme(ColorScheme scheme) {
    TextStyle style(double size, FontWeight weight, Color color) =>
        TextStyle(fontSize: size, fontWeight: weight, color: color);
    final primary = scheme.onSurface;
    final secondary = scheme.onSurfaceVariant;
    return TextTheme(
      displaySmall: style(34, FontWeight.w700, primary),
      headlineSmall: style(24, FontWeight.w700, primary),
      titleLarge: style(20, FontWeight.w700, primary),
      titleMedium: style(16, FontWeight.w600, primary),
      bodyMedium: style(14, FontWeight.w400, primary),
      bodySmall: style(13, FontWeight.w400, secondary),
      labelMedium: style(12, FontWeight.w600, primary),
      labelLarge: style(14, FontWeight.w600, primary),
    );
  }

  static ThemeData _build(ColorScheme scheme, StudyFlowColors semantic) {
    final isDark = scheme.brightness == Brightness.dark;
    final textTheme = _textTheme(scheme);
    const buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(StudyFlowRadius.medium)),
    );
    const buttonMinSize = Size(64, kStudyFlowMinTapTarget);
    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(StudyFlowRadius.medium),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
      textTheme: textTheme,
      scaffoldBackgroundColor: scheme.surface,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      extensions: <ThemeExtension<dynamic>>[semantic],
      cardTheme: CardThemeData(
        color: scheme.surfaceContainer,
        // Light: elevation 1 shadow. Dark: no shadow, 1px outline.
        elevation: isDark ? 0 : 1,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StudyFlowRadius.card),
          side: isDark
              ? BorderSide(color: scheme.outlineVariant)
              : BorderSide.none,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(StudyFlowRadius.sheet),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(StudyFlowRadius.sheet),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonMinSize,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonMinSize,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: buttonMinSize,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: scheme.surfaceContainer,
        border: inputBorder(scheme.outlineVariant),
        enabledBorder: inputBorder(scheme.outlineVariant),
        focusedBorder: inputBorder(scheme.primary, 2),
        errorBorder: inputBorder(scheme.error),
        focusedErrorBorder: inputBorder(scheme.error, 2),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: StudyFlowSpacing.lg,
          vertical: StudyFlowSpacing.md,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainer,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: WidgetStatePropertyAll(textTheme.labelMedium),
      ),
    );
  }
}
