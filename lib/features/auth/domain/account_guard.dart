/// Protects what an account leaves outside the app, where no provider removes
/// it (SF-029, D-049). Add it to `accountGuardsProvider`.
abstract interface class AccountGuard {
  /// Completes when nothing of any account can appear any more. Called before
  /// every sign-out and every sign-in. An error, or no answer in time, stops
  /// both. [change] identifies this one attempt.
  Future<void> beforeAccountChange(Object change);

  /// [change] failed: undo [beforeAccountChange], also while it is still
  /// running. Does nothing once the account has changed or a newer change has
  /// begun: a registration can fail late, while the student already logs out.
  void accountChangeFailed(Object change);
}
