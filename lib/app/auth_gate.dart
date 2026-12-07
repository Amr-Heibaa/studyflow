import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/studyflow_tokens.dart';
import '../core/widgets/widgets.dart';
import 'app_shell.dart';

/// Authentication state as seen by navigation.
enum AuthStatus {
  /// Still checking (shows the splash/loading view).
  unknown,

  /// No signed-in student: show the auth flow (S01–S03).
  signedOut,

  /// A student is signed in: show the tab shell.
  signedIn,
}

/// The navigation seam between authentication and the app (SF-007).
///
/// **PLACEHOLDER — not real authentication.** In SF-007 this is derived only
/// from [devPreviewSessionProvider], an in-memory, debug-build-only switch.
/// SF-009 replaces this provider's body with one that maps
/// `AuthRepository.watchAuthState()` to [AuthStatus] (and SF-010/SF-034 add the
/// first-time-setup branch). Widgets and tests must depend on this provider,
/// never on the dev switch directly. Tests override it:
///
/// ```dart
/// ProviderScope(
///   overrides: [authStatusProvider.overrideWithValue(AuthStatus.signedIn)],
///   child: const StudyFlowApp(),
/// )
/// ```
final authStatusProvider = Provider<AuthStatus>((ref) {
  final previewing = ref.watch(devPreviewSessionProvider);
  return previewing ? AuthStatus.signedIn : AuthStatus.signedOut;
});

/// DEVELOPMENT ONLY: lets developers open the tab shell without an account
/// while SF-009 is not merged. It can only be switched on from the button on
/// [AuthPlaceholderScreen], which exists only in debug builds
/// ([kDebugMode]); release builds have no way to set it. Removed by SF-009.
final devPreviewSessionProvider = NotifierProvider<DevPreviewSession, bool>(
  DevPreviewSession.new,
);

class DevPreviewSession extends Notifier<bool> {
  @override
  bool build() => false;

  void enter() {
    assert(kDebugMode, 'Development preview is debug-only');
    if (kDebugMode) state = true;
  }

  void exit() => state = false;
}

/// Chooses between splash, auth flow and the tab shell from
/// [authStatusProvider].
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(authStatusProvider)) {
      AuthStatus.unknown => const Scaffold(body: LoadingView()),
      AuthStatus.signedOut => const AuthPlaceholderScreen(),
      AuthStatus.signedIn => const AppShell(),
    };
  }
}

/// Stand-in for Splash/Login/Register (S01–S03) until SF-009.
class AuthPlaceholderScreen extends ConsumerWidget {
  const AuthPlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(StudyFlowSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.school_outlined,
                    size: 56,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: StudyFlowSpacing.lg),
                  Text(
                    'StudyFlow',
                    style: theme.textTheme.displaySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: StudyFlowSpacing.xs),
                  Text(
                    'Plan smarter. Study better.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: StudyFlowSpacing.xxl),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(
                        StudyFlowSpacing.cardPadding,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const PlaceholderBadge(),
                          const SizedBox(height: StudyFlowSpacing.sm),
                          Text(
                            'Sign-in is not available yet',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: StudyFlowSpacing.xs),
                          Text(
                            'Email registration and login arrive with '
                            'SF-009. No account is created or checked in '
                            'this build.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (kDebugMode) ...[
                    const SizedBox(height: StudyFlowSpacing.xl),
                    OutlinedButton.icon(
                      key: const Key('devPreviewButton'),
                      onPressed: () =>
                          ref.read(devPreviewSessionProvider.notifier).enter(),
                      icon: const Icon(Icons.developer_mode),
                      label: const Text('Open app shell (development only)'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
