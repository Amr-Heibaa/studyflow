import 'package:material_ui/material_ui.dart';

/// Root widget of StudyFlow.
///
/// Foundation placeholder created for SF-001. The real app shell, the full
/// Material 3 theme tokens and the auth navigation seam belong to SF-007.
class StudyFlowApp extends StatelessWidget {
  const StudyFlowApp({super.key});

  /// Approved primary colour from the V1.2 design reference.
  static const Color seedColor = Color(0xFF635BDB);

  @override
  Widget build(BuildContext context) {
    final light = ColorScheme.fromSeed(seedColor: seedColor);
    final dark = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.dark,
    );
    return MaterialApp(
      title: 'StudyFlow',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: light),
      darkTheme: ThemeData(colorScheme: dark),
      home: const FoundationPlaceholderScreen(),
    );
  }
}

/// Temporary home screen until SF-007 delivers the navigation shell.
class FoundationPlaceholderScreen extends StatelessWidget {
  const FoundationPlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Text('Plan smarter. Study better.')),
    );
  }
}
