import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/auth_gate.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/core/theme/studyflow_colors.dart';
import 'package:studyflow/core/theme/studyflow_tokens.dart';
import 'package:studyflow/core/theme/theme_mode_provider.dart';

import 'test_harness.dart';

/// WCAG contrast ratio between two opaque colours.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('AppTheme.light', () {
    final theme = AppTheme.light();
    final scheme = theme.colorScheme;

    test('uses Material 3, light brightness and approved tokens', () {
      expect(theme.useMaterial3, isTrue);
      expect(scheme.brightness, Brightness.light);
      expect(scheme.primary, const Color(0xFF635BDB));
      expect(scheme.tertiary, const Color(0xFF14B8A6));
      expect(scheme.error, const Color(0xFFB91C1C)); // D-045
      expect(scheme.surface, const Color(0xFFF8F9FC));
      expect(scheme.onSurface, const Color(0xFF1E293B));
      expect(scheme.onSurfaceVariant, const Color(0xFF64748B));
      expect(theme.scaffoldBackgroundColor, const Color(0xFFF8F9FC));
    });

    test('type scale follows prototype V1.2', () {
      final t = theme.textTheme;
      expect(t.displaySmall!.fontSize, 34);
      expect(t.displaySmall!.fontWeight, FontWeight.w700);
      expect(t.headlineSmall!.fontSize, 24);
      expect(t.titleLarge!.fontSize, 20);
      expect(t.titleMedium!.fontSize, 16);
      expect(t.titleMedium!.fontWeight, FontWeight.w600);
      expect(t.bodyMedium!.fontSize, 14);
      expect(t.bodySmall!.fontSize, 13);
      expect(t.labelMedium!.fontSize, 12);
    });

    test('shapes follow prototype V1.2 and buttons meet 48dp', () {
      final card = theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(card.borderRadius, BorderRadius.circular(StudyFlowRadius.card));
      final dialog = theme.dialogTheme.shape! as RoundedRectangleBorder;
      expect(dialog.borderRadius, BorderRadius.circular(StudyFlowRadius.sheet));
      final minSize = theme.filledButtonTheme.style!.minimumSize!.resolve({});
      expect(minSize!.height, greaterThanOrEqualTo(kStudyFlowMinTapTarget));
      expect(theme.cardTheme.elevation, 1);
    });

    test('temporary system font is recorded (Inter pending, D-010)', () {
      expect(AppTheme.fontFamily, isNull);
    });
  });

  group('AppTheme.dark', () {
    final theme = AppTheme.dark();
    final scheme = theme.colorScheme;

    test('uses dark brightness and approved dark tokens', () {
      expect(theme.useMaterial3, isTrue);
      expect(scheme.brightness, Brightness.dark);
      expect(scheme.primary, const Color(0xFFA9A4F7));
      expect(scheme.surface, const Color(0xFF0E1120));
      expect(scheme.surfaceContainer, const Color(0xFF181C2E));
      expect(scheme.onSurface, const Color(0xFFE2E8F0));
      expect(scheme.onSurfaceVariant, const Color(0xFF94A3B8));
    });

    test('cards use an outline instead of a shadow', () {
      expect(theme.cardTheme.elevation, 0);
      final card = theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(card.side, isNot(BorderSide.none));
    });
  });

  group('StudyFlowColors ThemeExtension', () {
    test('is registered in both themes with the approved fills', () {
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        final c = theme.extension<StudyFlowColors>();
        expect(c, isNotNull);
        expect(c!.success, const Color(0xFF14B8A6));
        expect(c.warning, const Color(0xFFF59E0B));
        expect(c.urgent, const Color(0xFFEF4444));
      }
      expect(
        AppTheme.light().extension<StudyFlowColors>(),
        StudyFlowColors.light,
      );
      expect(
        AppTheme.dark().extension<StudyFlowColors>(),
        StudyFlowColors.dark,
      );
    });

    test('light "on" tones match prototype V1.2', () {
      const c = StudyFlowColors.light;
      expect(c.onSuccessTint, const Color(0xFF0F766E));
      expect(c.onWarningTint, const Color(0xFFB45309));
      expect(c.onUrgentTint, const Color(0xFFB91C1C)); // D-011
    });

    test('copyWith replaces only the given colour', () {
      final c = StudyFlowColors.light.copyWith(urgent: const Color(0xFF000000));
      expect(c.urgent, const Color(0xFF000000));
      expect(c.success, StudyFlowColors.light.success);
    });

    test('lerp interpolates and ignores foreign extensions', () {
      final mid = StudyFlowColors.light.lerp(StudyFlowColors.dark, 0.5);
      expect(
        mid.onUrgentTint,
        Color.lerp(
          StudyFlowColors.light.onUrgentTint,
          StudyFlowColors.dark.onUrgentTint,
          0.5,
        ),
      );
      expect(StudyFlowColors.light.lerp(null, 0.5), StudyFlowColors.light);
    });

    testWidgets('context.studyFlowColors reads the active theme', (
      tester,
    ) async {
      late StudyFlowColors read;
      await pumpThemed(
        tester,
        Builder(
          builder: (context) {
            read = context.studyFlowColors;
            return const SizedBox();
          },
        ),
        brightness: Brightness.dark,
      );
      expect(read, StudyFlowColors.dark);
    });
  });

  group('contrast (WCAG AA 4.5:1 for text)', () {
    test('main text on surfaces and cards', () {
      for (final theme in [AppTheme.light(), AppTheme.dark()]) {
        final s = theme.colorScheme;
        expect(contrast(s.onSurface, s.surface), greaterThanOrEqualTo(4.5));
        expect(
          contrast(s.onSurface, s.surfaceContainer),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(s.onSurfaceVariant, s.surfaceContainer),
          greaterThanOrEqualTo(4.5),
        );
        expect(contrast(s.onPrimary, s.primary), greaterThanOrEqualTo(4.5));
      }
    });

    // SFP-47. Forms are covered in error_text_contrast_test.dart.
    test('error text on the page; light also on cards and buttons', () {
      final light = AppTheme.light().colorScheme;
      final dark = AppTheme.dark().colorScheme;
      for (final (text, background) in [
        (light.error, light.surface),
        (light.error, light.surfaceContainer),
        (light.onError, light.error),
        (dark.error, dark.surface),
      ]) {
        expect(contrast(text, background), greaterThanOrEqualTo(4.5));
      }
    });

    test('semantic text on its tint', () {
      for (final c in [StudyFlowColors.light, StudyFlowColors.dark]) {
        expect(
          contrast(c.onSuccessTint, c.successTint),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(c.onWarningTint, c.warningTint),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(c.onUrgentTint, c.urgentTint),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  });

  group('theme mode', () {
    test('defaults to system and can be changed', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(themeModeProvider), ThemeMode.system);
      container.read(themeModeProvider.notifier).setMode(ThemeMode.dark);
      expect(container.read(themeModeProvider), ThemeMode.dark);
    });

    testWidgets('app follows the selected mode', (tester) async {
      await pumpStudyFlowApp(
        tester,
        overrides: [authStatusProvider.overrideWithValue(AuthStatus.signedIn)],
      );
      final context = tester.element(find.byType(NavigationBar));
      expect(Theme.of(context).brightness, Brightness.light);

      final container = ProviderScope.containerOf(context);
      container.read(themeModeProvider.notifier).setMode(ThemeMode.dark);
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(NavigationBar))).brightness,
        Brightness.dark,
      );
    });
  });
}
