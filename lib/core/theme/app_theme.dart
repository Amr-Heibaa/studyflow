import 'package:material_ui/material_ui.dart';

import 'studyflow_colors.dart';
import 'studyflow_tokens.dart';

/// The light and dark themes.
abstract final class AppTheme {
  static const String? fontFamily = null;

  /// Builds the light theme.
  static ThemeData light() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: StudyFlowPalette.primary,
          brightness: Brightness.light,
        ).copyWith(
          primary: StudyFlowPalette.primary,
          onPrimary: Colors.white,
          tertiary: StudyFlowPalette.success,
          error: StudyFlowPalette.urgentText,
          surface: StudyFlowPalette.backgroundLight,
          onSurface: StudyFlowPalette.textPrimary,
          onSurfaceVariant: StudyFlowPalette.textSecondary,
          surfaceContainer: StudyFlowPalette.cardLight,
          surfaceContainerLow: StudyFlowPalette.cardLight,
        );
    return _build(scheme, StudyFlowColors.light);
  }

  /// Builds the dark theme.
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

  /// Sets the text sizes and weights.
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

  /// Builds a theme from the given colours.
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
