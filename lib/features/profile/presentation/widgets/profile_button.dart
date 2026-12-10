import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/profile_validators.dart';
import '../../providers/profile_providers.dart';
import '../screens/profile_screen.dart';

/// App-bar action showing the student's initials; opens Profile (S24),
/// which hosts log out (SF-010).
class ProfileButton extends ConsumerWidget {
  const ProfileButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final name = ref.watch(studentProfileProvider).value?.fullName;
    return IconButton(
      key: const Key('profileButton'),
      tooltip: 'Profile',
      onPressed: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const ProfileScreen())),
      icon: CircleAvatar(
        radius: 16,
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
        child: name == null
            ? const Icon(Icons.person_outline, size: 18)
            : Text(
                ProfileValidators.initials(name),
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: scheme.onPrimaryContainer),
              ),
      ),
    );
  }
}
