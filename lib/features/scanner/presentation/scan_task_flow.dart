import 'package:material_ui/material_ui.dart';

import 'screens/academic_scanner_screen.dart';
import 'screens/extracted_task_review_screen.dart';

/// Opens the scanner, then the review screen.
Future<void> openTaskScanner(BuildContext context) async {
  var reviewing = false;
  final saved = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (scannerContext) => AcademicScannerScreen(
        onTextRecognized: (text) async {
          if (reviewing) return;
          reviewing = true;
          final navigator = Navigator.of(scannerContext);
          final saved = await navigator.push<bool>(
            MaterialPageRoute(
              builder: (_) => ExtractedTaskReviewScreen(recognizedText: text),
            ),
          );
          reviewing = false;
          if (saved == true && scannerContext.mounted) navigator.pop(true);
        },
      ),
    ),
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Task saved.')));
  }
}
