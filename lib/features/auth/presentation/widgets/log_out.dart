import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/widgets.dart';
import '../../providers/auth_providers.dart';

/// Asks, then logs out through [authControllerProvider]. Used by Profile
/// (S24) and Settings (S25).
Future<void> confirmLogOut(BuildContext context) async {
  final ok = await showConfirmDialog(
    context,
    title: 'Log out?',
    message: 'You can log back in any time with your email.',
    confirmLabel: 'Log out',
  );
  if (!ok || !context.mounted) return;
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  // Leave the pushed screens first so nothing of this account stays above
  // the login screen.
  Navigator.of(context).popUntil((route) => route.isFirst);
  // Those screens are gone, so keep the controller alive to see the result.
  final logout = container.listen(authControllerProvider, (_, _) {});
  await container.read(authControllerProvider.notifier).logout();
  final error = logout.read().error;
  logout.close();
  if (error != null && messenger.mounted) {
    messenger.showSnackBar(SnackBar(content: Text(authErrorMessage(error))));
  }
}
