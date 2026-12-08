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

  Future<void> updateSettings(UserSettings settings);
}
