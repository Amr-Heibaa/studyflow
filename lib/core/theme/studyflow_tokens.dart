import 'package:material_ui/material_ui.dart';

/// The app's base colours.
abstract final class StudyFlowPalette {
  static const Color primary = Color(0xFF635BDB);
  static const Color success = Color(0xFF14B8A6);
  static const Color warning = Color(0xFFF59E0B);
  static const Color urgent = Color(0xFFEF4444);

  static const Color successText = Color(0xFF0F766E);
  static const Color warningText = Color(0xFFB45309);

  static const Color urgentText = Color(0xFFB91C1C);

  static const Color textPrimary = Color(0xFF1E293B);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color backgroundLight = Color(0xFFF8F9FC);
  static const Color cardLight = Color(0xFFFFFFFF);

  static const Color surfaceDark = Color(0xFF0E1120);
  static const Color cardDark = Color(0xFF181C2E);
  static const Color textPrimaryDark = Color(0xFFE2E8F0);
  static const Color textSecondaryDark = Color(0xFF94A3B8);
  static const Color primaryDark = Color(0xFFA9A4F7);
}

/// The standard spacing sizes.
abstract final class StudyFlowSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  static const double screenPadding = lg;

  static const double cardPadding = lg;

  static const double listGap = sm;

  static const double sectionGap = lg;
}

/// The standard corner sizes.
abstract final class StudyFlowRadius {
  static const double small = 10;
  static const double medium = 12;
  static const double card = 16;
  static const double sheet = 24;
}

const double kStudyFlowMinTapTarget = 48;
