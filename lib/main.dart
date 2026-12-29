import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/studyflow_app.dart';
import 'core/services/firebase_bootstrap.dart';
import 'core/utils/time_zone_converter.dart';

/// Starts Firebase, then opens the app.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  TimeZoneBootstrap.initialize();
  final firebaseEnvironment = await FirebaseBootstrap.initialize();

  runApp(
    ProviderScope(
      overrides: [
        firebaseEnvironmentProvider.overrideWithValue(firebaseEnvironment),
      ],
      child: const StudyFlowApp(),
    ),
  );
}
