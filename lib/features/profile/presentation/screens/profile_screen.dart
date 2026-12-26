import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../models/student_profile.dart';
import '../../../auth/presentation/widgets/log_out.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../domain/profile_validators.dart';
import '../../providers/profile_providers.dart';

/// S24 — Profile (SF-010): the signed-in student's own name, email,
/// university and time zone, with editing and log out.
///
/// Email is the login identity managed by Firebase Auth, so it is shown but
/// not edited here. The app bar opens Settings (S25).
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _university = TextEditingController();
  final _timeZone = TextEditingController();
  var _editing = false;

  @override
  void dispose() {
    _name.dispose();
    _university.dispose();
    _timeZone.dispose();
    super.dispose();
  }

  void _startEditing(StudentProfile profile) => setState(() {
    _name.text = profile.fullName;
    _university.text = profile.university ?? '';
    _timeZone.text = profile.timeZone;
    _editing = true;
  });

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final saved = await ref
        .read(profileControllerProvider.notifier)
        .save(
          fullName: _name.text,
          university: _university.text,
          timeZone: _timeZone.text,
        );
    if (!mounted || !saved) return;
    setState(() => _editing = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Profile updated')));
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(studentProfileProvider);
    final save = ref.watch(profileControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            key: const Key('openSettings'),
            tooltip: 'Settings',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: switch (profile) {
                AsyncValue(value: final StudentProfile value) => ListView(
                  padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
                  children: [_content(value, save)],
                ),
                AsyncValue(hasError: true) => ErrorView(
                  title: 'Could not load your profile',
                  message: profileErrorMessage,
                  onRetry: () => ref.invalidate(studentProfileOf),
                ),
                AsyncValue(isLoading: true) => const LoadingView(),
                _ => const EmptyStateView(
                  icon: Icons.person_off_outlined,
                  title: 'Profile not found',
                  message: 'Log out and sign in again to repair your account.',
                ),
              },
            ),
            // Always reachable, whatever state the profile is in.
            Padding(
              padding: const EdgeInsets.all(StudyFlowSpacing.screenPadding),
              child: SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  key: const Key('profileLogout'),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: save.isLoading
                      ? null
                      : () => confirmLogOut(context),
                  icon: const Icon(Icons.logout),
                  label: const Text('Log out'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(StudentProfile profile, AsyncValue<void> save) {
    final theme = Theme.of(context);
    final university = profile.university ?? 'University not set';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(StudyFlowSpacing.xl),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 40,
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                  child: Text(
                    ProfileValidators.initials(profile.fullName),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: theme.colorScheme.onPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: StudyFlowSpacing.md),
                Text(
                  profile.fullName,
                  key: const Key('profileHeaderName'),
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                Text(
                  profile.email,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(university, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ),
        const SizedBox(height: StudyFlowSpacing.md),
        if (_editing)
          _editCard(profile, save)
        else ...[
          Card(
            child: Column(
              children: [
                _Row(label: 'Student name', value: profile.fullName),
                _Row(label: 'Email', value: profile.email),
                _Row(label: 'University', value: university),
                _Row(label: 'Time zone', value: profile.timeZone),
              ],
            ),
          ),
          const SizedBox(height: StudyFlowSpacing.md),
          FilledButton.tonalIcon(
            key: const Key('editProfile'),
            onPressed: () => _startEditing(profile),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit profile'),
          ),
        ],
      ],
    );
  }

  Widget _editCard(StudentProfile profile, AsyncValue<void> save) {
    final theme = Theme.of(context);
    final saving = save.isLoading;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(StudyFlowSpacing.cardPadding),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('profileName'),
                controller: _name,
                enabled: !saving,
                decoration: const InputDecoration(labelText: 'Student name'),
                textCapitalization: TextCapitalization.words,
                validator: ProfileValidators.fullName,
              ),
              const SizedBox(height: StudyFlowSpacing.md),
              TextFormField(
                key: const Key('profileEmail'),
                initialValue: profile.email,
                enabled: false,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  helperText: 'Your login email cannot be changed here.',
                ),
              ),
              const SizedBox(height: StudyFlowSpacing.md),
              TextFormField(
                key: const Key('profileUniversity'),
                controller: _university,
                enabled: !saving,
                decoration: const InputDecoration(
                  labelText: 'University (optional)',
                  hintText: 'Not set',
                ),
                textCapitalization: TextCapitalization.words,
                validator: ProfileValidators.university,
              ),
              const SizedBox(height: StudyFlowSpacing.md),
              TextFormField(
                key: const Key('profileTimeZone'),
                controller: _timeZone,
                enabled: !saving,
                decoration: const InputDecoration(
                  labelText: 'Time zone',
                  helperText: 'IANA name, e.g. Africa/Cairo',
                ),
                validator: ProfileValidators.timeZone,
              ),
              if (save.hasError) ...[
                const SizedBox(height: StudyFlowSpacing.md),
                Text(
                  profileErrorMessage,
                  key: const Key('profileError'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: StudyFlowSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('cancelProfile'),
                      onPressed: saving
                          ? null
                          : () => setState(() => _editing = false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: StudyFlowSpacing.sm),
                  Expanded(
                    child: FilledButton(
                      key: const Key('saveProfile'),
                      onPressed: saving ? null : _save,
                      child: saving
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save profile'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      title: Text(
        label,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 200),
        child: Text(
          value,
          textAlign: TextAlign.end,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium,
        ),
      ),
    );
  }
}
