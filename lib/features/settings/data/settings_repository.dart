import '../../../models/user_settings.dart';

/// Owner-scoped settings persistence contract (`users/{uid}/settings/main`).
///
/// Implementations own authentication scoping, timestamp mapping, validation
/// and storage failures. A change to session, break or daily-limit minutes is
/// planning-affecting and increments `plannerState/current.inputRevision` in
/// the same write; theme and notification changes are not.
abstract interface class SettingsRepository {
  /// Watches the settings document. Emits [UserSettings.defaults] while no
  /// document exists yet, so callers always get a usable value.
  Stream<UserSettings> watchSettings();

  /// Replaces every setting with [settings]. A change saved elsewhere since
  /// [settings] was read is overwritten; prefer [editSettings].
  Future<void> updateSettings(UserSettings settings);

  /// Applies [change] to the latest stored settings in one transaction, so
  /// edits from another screen or device are kept (D-046).
  ///
  /// [change] must only use `current.copyWith(...)` with the fields it edits:
  /// it runs again when the stored settings change during the save.
  Future<void> editSettings(UserSettings Function(UserSettings current) change);
}
