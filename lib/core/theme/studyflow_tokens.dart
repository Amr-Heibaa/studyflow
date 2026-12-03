import 'package:material_ui/material_ui.dart';

/// Raw design tokens from the approved prototype V1.2
/// (`docs/design/StudyFlow_Prototype_V1.2.html`, "Design system & Flutter
/// handoff" panel) and `docs/UI_UX_DESIGN.md`.
///
/// Feature code must not use these constants directly for colours: read
/// `Theme.of(context).colorScheme` or `context.studyFlowColors` instead so
/// light and dark themes stay correct. Spacing and radius constants may be
/// used directly.
abstract final class StudyFlowPalette {
  // Brand and semantic fills (same in light and dark).
  static const Color primary = Color(0xFF635BDB);
  static const Color success = Color(0xFF14B8A6);
  static const Color warning = Color(0xFFF59E0B);
  static const Color urgent = Color(0xFFEF4444);

  // Darker "on" tones for text/icons on tinted (light) surfaces.
  static const Color successText = Color(0xFF0F766E);
  static const Color warningText = Color(0xFFB45309);

  /// Prototype V1.2 lists #DC2626, which reaches only 4.2:1 on the urgent
  /// tint; #B91C1C (5.7:1) meets WCAG AA for small text (proposed decision D-P06).
  static const Color urgentText = Color(0xFFB91C1C);

  // Light theme neutrals.
  static const Color textPrimary = Color(0xFF1E293B);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color backgroundLight = Color(0xFFF8F9FC);
  static const Color cardLight = Color(0xFFFFFFFF);

  // Dark theme neutrals.
  static const Color surfaceDark = Color(0xFF0E1120);
  static const Color cardDark = Color(0xFF181C2E);
  static const Color textPrimaryDark = Color(0xFFE2E8F0);
  static const Color textSecondaryDark = Color(0xFF94A3B8);
  static const Color primaryDark = Color(0xFFA9A4F7);
}

/// 4-pt spacing grid (prototype V1.2).
abstract final class StudyFlowSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Horizontal padding of every screen.
  static const double screenPadding = lg;

  /// Inner padding of cards.
  static const double cardPadding = lg;

  /// Gap between list items.
  static const double listGap = sm;

  /// Gap between page sections.
  static const double sectionGap = lg;
}

/// Corner radii (prototype V1.2).
abstract final class StudyFlowRadius {
  static const double small = 10; // small buttons, chips
  static const double medium = 12; // inputs, buttons
  static const double card = 16; // cards
  static const double sheet = 24; // dialogs, bottom sheets
}

/// Minimum interactive size (Material / Android accessibility guidance).
const double kStudyFlowMinTapTarget = 48;
