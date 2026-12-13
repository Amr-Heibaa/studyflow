import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/studyflow_app.dart';
import 'core/services/firebase_bootstrap.dart';
import 'core/utils/time_zone_converter.dart';

Future<void> main() async {
  // Firebase talks to the platform, so the engine binding must exist first.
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
