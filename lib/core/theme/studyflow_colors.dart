import 'package:material_ui/material_ui.dart';

import 'studyflow_tokens.dart';

/// Extra colours such as urgent, success and warning.
@immutable
class StudyFlowColors extends ThemeExtension<StudyFlowColors> {
  const StudyFlowColors({
    required this.success,
    required this.warning,
    required this.urgent,
    required this.onSuccessTint,
    required this.onWarningTint,
    required this.onUrgentTint,
    required this.successTint,
    required this.warningTint,
    required this.urgentTint,
  });

  final Color success;
  final Color warning;
  final Color urgent;
  final Color onSuccessTint;
  final Color onWarningTint;
  final Color onUrgentTint;
  final Color successTint;
  final Color warningTint;
  final Color urgentTint;

  static const StudyFlowColors light = StudyFlowColors(
    success: StudyFlowPalette.success,
    warning: StudyFlowPalette.warning,
    urgent: StudyFlowPalette.urgent,
    onSuccessTint: StudyFlowPalette.successText,
    onWarningTint: StudyFlowPalette.warningText,
    onUrgentTint: StudyFlowPalette.urgentText,
    successTint: Color(0xFFE6F7F5),
    warningTint: Color(0xFFFEF3E2),
    urgentTint: Color(0xFFFDECEC),
  );

  static const StudyFlowColors dark = StudyFlowColors(
    success: StudyFlowPalette.success,
    warning: StudyFlowPalette.warning,
    urgent: StudyFlowPalette.urgent,
    onSuccessTint: StudyFlowPalette.success,
    onWarningTint: StudyFlowPalette.warning,
    onUrgentTint: Color(0xFFF87171),
    successTint: Color(0xFF12302F),
    warningTint: Color(0xFF33281A),
    urgentTint: Color(0xFF3A1E25),
  );

  @override
  StudyFlowColors copyWith({
    Color? success,
    Color? warning,
    Color? urgent,
    Color? onSuccessTint,
    Color? onWarningTint,
    Color? onUrgentTint,
    Color? successTint,
    Color? warningTint,
    Color? urgentTint,
  }) {
    return StudyFlowColors(
      success: success ?? this.success,
      warning: warning ?? this.warning,
      urgent: urgent ?? this.urgent,
      onSuccessTint: onSuccessTint ?? this.onSuccessTint,
      onWarningTint: onWarningTint ?? this.onWarningTint,
      onUrgentTint: onUrgentTint ?? this.onUrgentTint,
      successTint: successTint ?? this.successTint,
      warningTint: warningTint ?? this.warningTint,
      urgentTint: urgentTint ?? this.urgentTint,
    );
  }

  @override
  StudyFlowColors lerp(ThemeExtension<StudyFlowColors>? other, double t) {
    if (other is! StudyFlowColors) return this;
    return StudyFlowColors(
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      urgent: Color.lerp(urgent, other.urgent, t)!,
      onSuccessTint: Color.lerp(onSuccessTint, other.onSuccessTint, t)!,
      onWarningTint: Color.lerp(onWarningTint, other.onWarningTint, t)!,
      onUrgentTint: Color.lerp(onUrgentTint, other.onUrgentTint, t)!,
      successTint: Color.lerp(successTint, other.successTint, t)!,
      warningTint: Color.lerp(warningTint, other.warningTint, t)!,
      urgentTint: Color.lerp(urgentTint, other.urgentTint, t)!,
    );
  }
}

/// A shortcut to read these colours in a widget.
extension StudyFlowColorsContext on BuildContext {
  StudyFlowColors get studyFlowColors =>
      Theme.of(this).extension<StudyFlowColors>() ?? StudyFlowColors.light;
}
