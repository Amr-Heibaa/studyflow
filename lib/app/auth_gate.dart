import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/studyflow_tokens.dart';
import '../core/widgets/widgets.dart';
import '../features/auth/presentation/screens/auth_flow_screen.dart';
import '../features/auth/providers/auth_providers.dart';
import 'app_shell.dart';

/// Authentication state as seen by navigation.
enum AuthStatus {
  /// Still checking, or preparing a signed-in account (shows the splash).
  unknown,

  /// No signed-in student: show the auth flow (S02–S03).
  signedOut,

  /// A student is signed in and their account documents exist: show the
  /// tab shell.
  signedIn,
}

/// The navigation seam between authentication and the app (SF-007, SF-009).
///
/// Maps `AuthRepository.watchAuthState()` ([authStateProvider]) and the
/// idempotent account setup ([accountSetupProvider]) to [AuthStatus].
/// `signedIn` is reported only once the profile, settings and planner-state
/// documents are confirmed, so no screen ever runs against a half-created
/// account. SF-010/SF-034 add the first-time-setup branch. Widgets and tests
/// depend on this provider; tests may override it:
///
/// ```dart
/// ProviderScope(
///   overrides: [authStatusProvider.overrideWithValue(AuthStatus.signedIn)],
///   child: const StudyFlowApp(),
/// )
/// ```
final authStatusProvider = Provider<AuthStatus>((ref) {
  final auth = ref.watch(authStateProvider);
  if (!auth.hasValue) {
    // Still loading, or the auth stream failed: never open the shell.
    return auth.isLoading ? AuthStatus.unknown : AuthStatus.signedOut;
  }
  final user = auth.value;
  if (user == null) return AuthStatus.signedOut;
  final setup = ref.watch(accountSetupProvider(user.uid));
  return setup.hasValue && !setup.isLoading
      ? AuthStatus.signedIn
      : AuthStatus.unknown;
});

/// Chooses between splash, auth flow and the tab shell from
/// [authStatusProvider].
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(authStatusProvider)) {
      AuthStatus.unknown => const _PendingView(),
      AuthStatus.signedOut => const AuthFlowScreen(),
      AuthStatus.signedIn => const AppShell(),
    };
  }
}

/// Splash while auth resolves; retry screen if account setup failed.
class _PendingView extends ConsumerWidget {
  const _PendingView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(currentUidProvider);
    final setup = uid == null ? null : ref.watch(accountSetupProvider(uid));
    if (setup != null && setup.hasError && !setup.isLoading) {
      return AccountSetupErrorScreen(
        message: authErrorMessage(setup.error!),
        onRetry: () => ref.invalidate(accountSetupProvider(uid!)),
        onSignOut: () => ref.read(authControllerProvider.notifier).logout(),
      );
    }
    return const SplashScreen();
  }
}

/// S01 — Splash.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: scheme.primary,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(StudyFlowSpacing.lg),
              decoration: BoxDecoration(
                color: scheme.onPrimary,
                borderRadius: BorderRadius.circular(StudyFlowSpacing.xl),
              ),
              child: Icon(
                Icons.fact_check_outlined,
                size: 40,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: StudyFlowSpacing.lg),
            Text(
              'StudyFlow',
              style: text.headlineMedium?.copyWith(color: scheme.onPrimary),
            ),
            const SizedBox(height: StudyFlowSpacing.xs),
            Text(
              'Plan smarter. Study better.',
              style: text.bodyMedium?.copyWith(color: scheme.onPrimary),
            ),
            const SizedBox(height: StudyFlowSpacing.xl),
            CircularProgressIndicator(
              color: scheme.onPrimary,
              semanticsLabel: 'Loading',
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when a signed-in account's profile/settings could not be created
/// (e.g. offline right after registration). Retrying is safe: setup never
/// overwrites existing documents.
class AccountSetupErrorScreen extends StatelessWidget {
  const AccountSetupErrorScreen({
    super.key,
    required this.message,
    required this.onRetry,
    required this.onSignOut,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ErrorView(
                title: 'Account setup incomplete',
                message: message,
                onRetry: onRetry,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(StudyFlowSpacing.lg),
              child: TextButton(
                key: const Key('setupSignOut'),
                onPressed: onSignOut,
                child: const Text('Log out'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
