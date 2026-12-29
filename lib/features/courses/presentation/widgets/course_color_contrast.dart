import 'package:material_ui/material_ui.dart';

const _lightForeground = Color(0xFFFFFFFF);
const _darkForeground = Color(0xFF111827);

// Converts a hex value to a Flutter color.
Color courseColorFromHex(String hex) =>
    Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);

/// Chooses readable text for the course color.
Color courseColorForeground(Color background) =>
    ThemeData.estimateBrightnessForColor(background) == Brightness.dark
    ? _lightForeground
    : _darkForeground;
