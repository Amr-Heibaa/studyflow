import '../../../models/user_settings.dart';

/// The settings actions the app needs.
abstract interface class SettingsRepository {
  /// Watches the student's settings.
  Stream<UserSettings> watchSettings();

  /// Replaces all the settings.
  Future<void> updateSettings(UserSettings settings);

  /// Changes some settings and keeps the rest.
  Future<void> editSettings(UserSettings Function(UserSettings current) change);
}
