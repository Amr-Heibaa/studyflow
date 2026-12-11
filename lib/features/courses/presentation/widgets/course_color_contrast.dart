import 'package:material_ui/material_ui.dart';

const _lightForeground = Color(0xFFFFFFFF);
const _darkForeground = Color(0xFF111827);

Color courseColorFromHex(String hex) =>
    Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);

/// Chooses a stable high-contrast foreground from the course colour itself.
///
/// Course colours are user data and do not change with the app theme, so the
/// foreground must not depend on the current light/dark colour scheme.
Color courseColorForeground(Color background) =>
    ThemeData.estimateBrightnessForColor(background) == Brightness.dark
    ? _lightForeground
    : _darkForeground;
