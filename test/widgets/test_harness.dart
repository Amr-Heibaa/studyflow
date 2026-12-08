import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studyflow/app/studyflow_app.dart';
import 'package:studyflow/core/theme/app_theme.dart';
import 'package:studyflow/features/auth/data/auth_repository.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';

import '../auth/fake_auth_repository.dart';

/// Pumps the full app with optional provider overrides. Authentication uses
/// [auth] (default: a signed-out [FakeAuthRepository]), never Firebase.
Future<void> pumpStudyFlowApp(
  WidgetTester tester, {
  List<Override> overrides = const [],
  AuthRepository? auth,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth ?? FakeAuthRepository()),
        ...overrides,
      ],
      child: const StudyFlowApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// Pumps a single widget inside the StudyFlow theme.
Future<void> pumpThemed(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.light
          ? AppTheme.light()
          : AppTheme.dark(),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}
