import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/studyflow_tokens.dart';
import '../../domain/auth_validators.dart';
import '../../providers/auth_providers.dart';
import '../widgets/auth_widgets.dart';

/// Switches between login and register.
class AuthFlowScreen extends ConsumerStatefulWidget {
  const AuthFlowScreen({super.key});

  @override
  ConsumerState<AuthFlowScreen> createState() => _AuthFlowScreenState();
}

class _AuthFlowScreenState extends ConsumerState<AuthFlowScreen> {
  bool _registering = false;

  /// Opens the login or the register form.
  void _show({required bool register}) {
    ref.read(authControllerProvider.notifier).clearError();
    setState(() => _registering = register);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_registering,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _show(register: false);
      },
      child: _registering
          ? RegisterForm(onLogin: () => _show(register: false))
          : LoginForm(onRegister: () => _show(register: true)),
    );
  }
}

/// The login screen.
class LoginForm extends ConsumerStatefulWidget {
  const LoginForm({super.key, required this.onRegister});

  final VoidCallback onRegister;

  @override
  ConsumerState<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends ConsumerState<LoginForm> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Checks the fields, then logs in.
  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    ref
        .read(authControllerProvider.notifier)
        .login(email: _email.text, password: _password.text);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authControllerProvider);
    final theme = Theme.of(context);
    return _AuthScaffold(
      child: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _BrandRow(),
              const SizedBox(height: StudyFlowSpacing.xxl),
              Text('Welcome back', style: theme.textTheme.headlineMedium),
              const SizedBox(height: StudyFlowSpacing.xs),
              Text(
                'Log in to keep your week on track.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: StudyFlowSpacing.xl),
              AuthTextField(
                fieldKey: const Key('loginEmail'),
                label: 'Email',
                hint: 'name@university.edu',
                controller: _email,
                enabled: !state.isLoading,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                validator: AuthValidators.email,
              ),
              const SizedBox(height: StudyFlowSpacing.lg),
              PasswordField(
                fieldKey: const Key('loginPassword'),
                label: 'Password',
                controller: _password,
                enabled: !state.isLoading,
                textInputAction: TextInputAction.done,
                validator: AuthValidators.loginPassword,
                onSubmitted: (_) => _submit(),
              ),
              if (state.error case final error?) ...[
                const SizedBox(height: StudyFlowSpacing.lg),
                AuthErrorBanner(message: authErrorMessage(error)),
              ],
              const SizedBox(height: StudyFlowSpacing.xl),
              AuthSubmitButton(
                key: const Key('loginSubmit'),
                label: 'Log in',
                loading: state.isLoading,
                onPressed: _submit,
              ),
              const SizedBox(height: StudyFlowSpacing.lg),
              _SwitchPrompt(
                question: 'New to StudyFlow?',
                action: 'Create an account',
                actionKey: const Key('goToRegister'),
                onPressed: state.isLoading ? null : widget.onRegister,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The register screen.
class RegisterForm extends ConsumerStatefulWidget {
  const RegisterForm({super.key, required this.onLogin});

  final VoidCallback onLogin;

  @override
  ConsumerState<RegisterForm> createState() => _RegisterFormState();
}

class _RegisterFormState extends ConsumerState<RegisterForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Checks the fields, then creates the account.
  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    ref
        .read(authControllerProvider.notifier)
        .register(
          fullName: _name.text,
          email: _email.text,
          password: _password.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authControllerProvider);
    final theme = Theme.of(context);
    final enabled = !state.isLoading;
    return _AuthScaffold(
      child: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Back to log in',
                    icon: const Icon(Icons.arrow_back),
                    onPressed: enabled ? widget.onLogin : null,
                  ),
                  const SizedBox(width: StudyFlowSpacing.xs),
                  Expanded(
                    child: Text(
                      'Create account',
                      style: theme.textTheme.headlineSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: StudyFlowSpacing.xs),
              Text(
                'Set up StudyFlow in under two minutes.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: StudyFlowSpacing.xl),
              AuthTextField(
                fieldKey: const Key('registerName'),
                label: 'Full name',
                hint: 'e.g. Alex Rivera',
                controller: _name,
                enabled: enabled,
                keyboardType: TextInputType.name,
                autofillHints: const [AutofillHints.name],
                validator: AuthValidators.fullName,
              ),
              const SizedBox(height: StudyFlowSpacing.lg),
              AuthTextField(
                fieldKey: const Key('registerEmail'),
                label: 'University email',
                hint: 'name@university.edu',
                controller: _email,
                enabled: enabled,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                validator: AuthValidators.email,
              ),
              const SizedBox(height: StudyFlowSpacing.lg),
              PasswordField(
                fieldKey: const Key('registerPassword'),
                label: 'Password',
                controller: _password,
                enabled: enabled,
                autofillHints: const [AutofillHints.newPassword],
                validator: AuthValidators.newPassword,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: StudyFlowSpacing.sm),
              PasswordStrengthMeter(password: _password.text),
              const SizedBox(height: StudyFlowSpacing.xs),
              Text(
                'Use 8+ characters with a number and a capital letter.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: StudyFlowSpacing.lg),
              PasswordField(
                fieldKey: const Key('registerConfirm'),
                label: 'Confirm password',
                hint: 'Re-enter password',
                controller: _confirm,
                enabled: enabled,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                validator: (v) =>
                    AuthValidators.confirmPassword(v, _password.text),
                onSubmitted: (_) => _submit(),
              ),
              if (state.error case final error?) ...[
                const SizedBox(height: StudyFlowSpacing.lg),
                AuthErrorBanner(message: authErrorMessage(error)),
              ],
              const SizedBox(height: StudyFlowSpacing.xl),
              AuthSubmitButton(
                key: const Key('registerSubmit'),
                label: 'Create account',
                loading: state.isLoading,
                onPressed: _submit,
              ),
              const SizedBox(height: StudyFlowSpacing.lg),
              _SwitchPrompt(
                question: 'Already have an account?',
                action: 'Log in',
                actionKey: const Key('goToLogin'),
                onPressed: enabled ? widget.onLogin : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The page layout both forms use.
class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(StudyFlowSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// The app logo and name.
class _BrandRow extends StatelessWidget {
  const _BrandRow();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(StudyFlowSpacing.sm),
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            borderRadius: BorderRadius.circular(StudyFlowRadius.small),
          ),
          child: Icon(
            Icons.fact_check_outlined,
            color: theme.colorScheme.onPrimary,
            size: 22,
          ),
        ),
        const SizedBox(width: StudyFlowSpacing.md),
        Flexible(
          child: Text(
            'StudyFlow',
            style: theme.textTheme.titleLarge,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// The link to the other form.
class _SwitchPrompt extends StatelessWidget {
  const _SwitchPrompt({
    required this.question,
    required this.action,
    required this.actionKey,
    required this.onPressed,
  });

  final String question;
  final String action;
  final Key actionKey;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(question, style: Theme.of(context).textTheme.bodyMedium),
        TextButton(key: actionKey, onPressed: onPressed, child: Text(action)),
      ],
    );
  }
}
