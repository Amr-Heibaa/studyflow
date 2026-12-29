import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/widgets.dart';
import '../../providers/auth_providers.dart';

/// Asks before logging out.
Future<void> confirmLogOut(BuildContext context) async {
  final ok = await showConfirmDialog(
    context,
    title: 'Log out?',
    message: 'You can log back in any time with your email.',
    confirmLabel: 'Log out',
  );
  if (!ok || !context.mounted) return;
  await logOut(context);
}

/// Logs out, and offers a retry if it fails.
Future<void> logOut(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final navigator = Navigator.of(context)..popUntil((route) => route.isFirst);
  var again = true;
  while (again) {
    if (!navigator.mounted) return;
    final progress = DialogRoute<void>(
      context: navigator.context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(
          child: CircularProgressIndicator(semanticsLabel: 'Logging out'),
        ),
      ),
    );
    unawaited(navigator.push(progress));
    final logout = container.listen(authControllerProvider, (_, _) {});
    await container.read(authControllerProvider.notifier).logout();
    final error = logout.read().error;
    logout.close();
    if (!navigator.mounted) return;
    if (progress.isActive) navigator.removeRoute(progress);
    again =
        error != null &&
        await showConfirmDialog(
          navigator.context,
          title: 'You are still logged in',
          message: authErrorMessage(error),
          confirmLabel: 'Try again',
          cancelLabel: 'Not now',
        );
  }
}
