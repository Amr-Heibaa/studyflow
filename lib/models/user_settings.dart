import 'calendar_enums.dart';
import 'calendar_validation.dart';
import 'model_date_codec.dart';
import 'model_parsing.dart';
import 'model_validation_exception.dart';

/// The student's settings (`users/{uid}/settings/main`).
///
/// This is the only stored settings model. The planner's `StudyPreferences`
/// (SF-005) is a read-only view built from it; theme is applied by SF-023 and
/// notifications by SF-029.
final class UserSettings {
  factory UserSettings({
    required ThemePreference theme,
    required int sessionMinutes,
    required int breakMinutes,
    required int dailyLimitMinutes,
    required NotificationPreferences notifications,
    required DateTime updatedAt,
  }) {
    final errors = validateFields(
      sessionMinutes: sessionMinutes,
      breakMinutes: breakMinutes,
      dailyLimitMinutes: dailyLimitMinutes,
    );
    if (errors.isNotEmpty) {
      throw ModelValidationException('UserSettings', List.unmodifiable(errors));
    }
    return UserSettings._(
      theme: theme,
      sessionMinutes: sessionMinutes,
      breakMinutes: breakMinutes,
      dailyLimitMinutes: dailyLimitMinutes,
      notifications: notifications,
      updatedAt: updatedAt.toUtc(),
    );
  }

  /// Defaults from `DATABASE_DESIGN.md`: system theme, 50-minute sessions,
  /// 10-minute breaks, 240 minutes per day, every reminder type on.
  factory UserSettings.defaults({required DateTime updatedAt}) => UserSettings(
    theme: ThemePreference.system,
    sessionMinutes: defaultSessionMinutes,
    breakMinutes: defaultBreakMinutes,
    dailyLimitMinutes: defaultDailyLimitMinutes,
    notifications: const NotificationPreferences.allEnabled(),
    updatedAt: updatedAt,
  );

  const UserSettings._({
    required this.theme,
    required this.sessionMinutes,
    required this.breakMinutes,
    required this.dailyLimitMinutes,
    required this.notifications,
    required this.updatedAt,
  });

  factory UserSettings.fromMap({
    required Map<String, Object?> map,
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) => UserSettings(
    theme: readEnum(map, 'theme', ThemePreference.values),
    sessionMinutes: readInt(map, 'sessionMinutes'),
    breakMinutes: readInt(map, 'breakMinutes'),
    dailyLimitMinutes: readInt(map, 'dailyLimitMinutes'),
    notifications: NotificationPreferences.fromMap(
      _readMap(map, 'notifications'),
    ),
    updatedAt: readDateTime(map, 'updatedAt', dateCodec),
  );

  static const defaultSessionMinutes = 50;
  static const defaultBreakMinutes = 10;
  static const defaultDailyLimitMinutes = 240;

  final ThemePreference theme;

  /// Length of one planned study session, in minutes.
  final int sessionMinutes;

  /// Minimum break between consecutive sessions on the same local day (D-045).
  final int breakMinutes;

  /// Most study minutes (logged + planned) per local day.
  final int dailyLimitMinutes;
  final NotificationPreferences notifications;
  final DateTime updatedAt;

  /// Approved ranges (D-030): integer minutes, inclusive bounds, no other
  /// restrictions. Session 1–1440, break 0–1440, daily limit 1–1440.
  static List<String> validateFields({
    required int sessionMinutes,
    required int breakMinutes,
    required int dailyLimitMinutes,
  }) {
    final errors = <String>[];
    if (sessionMinutes <= 0 || sessionMinutes > minutesPerDay) {
      errors.add('sessionMinutes must be from 1 to $minutesPerDay');
    }
    if (breakMinutes < 0 || breakMinutes > minutesPerDay) {
      errors.add('breakMinutes must be from 0 to $minutesPerDay');
    }
    if (dailyLimitMinutes <= 0 || dailyLimitMinutes > minutesPerDay) {
      errors.add('dailyLimitMinutes must be from 1 to $minutesPerDay');
    }
    return errors;
  }

  Map<String, Object?> toMap({
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) => <String, Object?>{
    'theme': theme.name,
    'sessionMinutes': sessionMinutes,
    'breakMinutes': breakMinutes,
    'dailyLimitMinutes': dailyLimitMinutes,
    'notifications': notifications.toMap(),
    'updatedAt': dateCodec.encode(updatedAt),
  };

  UserSettings copyWith({
    ThemePreference? theme,
    int? sessionMinutes,
    int? breakMinutes,
    int? dailyLimitMinutes,
    NotificationPreferences? notifications,
    DateTime? updatedAt,
  }) => UserSettings(
    theme: theme ?? this.theme,
    sessionMinutes: sessionMinutes ?? this.sessionMinutes,
    breakMinutes: breakMinutes ?? this.breakMinutes,
    dailyLimitMinutes: dailyLimitMinutes ?? this.dailyLimitMinutes,
    notifications: notifications ?? this.notifications,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserSettings &&
          theme == other.theme &&
          sessionMinutes == other.sessionMinutes &&
          breakMinutes == other.breakMinutes &&
          dailyLimitMinutes == other.dailyLimitMinutes &&
          notifications == other.notifications &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(
    theme,
    sessionMinutes,
    breakMinutes,
    dailyLimitMinutes,
    notifications,
    updatedAt,
  );
}

/// Per-type reminder switches (`settings/main.notifications`).
///
/// Stored as `{"deadline": {"enabled": true}, …}` so SF-029 can add a lead
/// time per type without changing the shape. A type missing from storage
/// reads as enabled; an unknown type is rejected.
final class NotificationPreferences {
  const NotificationPreferences.allEnabled() : _disabled = const {};

  NotificationPreferences(Map<NotificationType, bool> enabled)
    : _disabled = Set.unmodifiable(
        enabled.entries.where((entry) => !entry.value).map((e) => e.key),
      );

  factory NotificationPreferences.fromMap(Map<String, Object?> map) {
    final enabled = <NotificationType, bool>{};
    for (final MapEntry(:key, :value) in map.entries) {
      final type = NotificationType.values.where((t) => t.name == key);
      if (type.isEmpty) {
        throw FormatException('Unknown notification type "$key".');
      }
      if (value is! Map) {
        throw FormatException('Expected notifications.$key to be a map.');
      }
      enabled[type.single] = readBool(
        Map<String, Object?>.from(value),
        'enabled',
      );
    }
    return NotificationPreferences(enabled);
  }

  final Set<NotificationType> _disabled;

  bool isEnabled(NotificationType type) => !_disabled.contains(type);

  NotificationPreferences withType(
    NotificationType type, {
    required bool enabled,
  }) => NotificationPreferences({
    for (final t in NotificationType.values)
      t: t == type ? enabled : isEnabled(t),
  });

  Map<String, Object?> toMap() => <String, Object?>{
    for (final type in NotificationType.values)
      type.name: <String, Object?>{'enabled': isEnabled(type)},
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NotificationPreferences &&
          NotificationType.values.every(
            (type) => isEnabled(type) == other.isEnabled(type),
          );

  @override
  int get hashCode => Object.hashAll(NotificationType.values.map(isEnabled));
}

Map<String, Object?> _readMap(Map<String, Object?> map, String field) {
  final value = map[field];
  if (value is Map) {
    return Map<String, Object?>.from(value);
  }
  throw FormatException('Expected "$field" to be a map.');
}
