import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/studyflow_tokens.dart';
import '../core/widgets/widgets.dart';
import '../features/auth/presentation/screens/auth_flow_screen.dart';
import '../features/auth/presentation/widgets/log_out.dart';
import '../features/auth/providers/auth_providers.dart';
import '../features/onboarding/presentation/screens/first_time_setup_screen.dart';
import '../features/onboarding/providers/onboarding_providers.dart';
import '../features/scanner/providers/scanner_providers.dart';
import 'app_shell.dart';

/// The sign-in states the app can be in.
enum AuthStatus { unknown, signedOut, signedIn, needsSetup }

/// Works out the current sign-in state.
final authStatusProvider = Provider<AuthStatus>((ref) {
  final auth = ref.watch(authStateProvider);
  if (!auth.hasValue) {
    return auth.isLoading ? AuthStatus.unknown : AuthStatus.signedOut;
  }
  final user = auth.value;
  if (user == null) return AuthStatus.signedOut;
  final setup = ref.watch(accountSetupProvider(user.uid));
  if (!setup.hasValue || setup.isLoading) return AuthStatus.unknown;
  return switch (ref.watch(firstTimeSetupProvider)) {
    FirstTimeSetup.checking => AuthStatus.unknown,
    FirstTimeSetup.required => AuthStatus.needsSetup,
    FirstTimeSetup.done => AuthStatus.signedIn,
  };
});

/// Opens the right screen for the sign-in state.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(scanImageCleanupProvider);
    return switch (ref.watch(authStatusProvider)) {
      AuthStatus.unknown => const _PendingView(),
      AuthStatus.signedOut => const AuthFlowScreen(),
      AuthStatus.signedIn => const AppShell(),
      AuthStatus.needsSetup => const FirstTimeSetupScreen(),
    };
  }
}

/// Shows the splash, or an error if account setup failed.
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
        onSignOut: () => logOut(context),
      );
    }
    return const SplashScreen();
  }
}

/// The splash screen.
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

/// Shown when account setup fails, with a retry button.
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
