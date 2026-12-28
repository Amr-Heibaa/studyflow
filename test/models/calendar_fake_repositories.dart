import 'dart:async';

import 'package:studyflow/features/calendar/data/availability_repository.dart';
import 'package:studyflow/features/calendar/data/class_repository.dart';
import 'package:studyflow/features/settings/data/settings_repository.dart';
import 'package:studyflow/models/models.dart';

/// In-memory [ClassRepository] for tests (planner tests included).
///
/// [inputRevision] counts planning-affecting writes the way a Firestore
/// implementation bumps `plannerState/current.inputRevision`.
final class FakeClassRepository implements ClassRepository {
  FakeClassRepository({Iterable<TimetableClass> seed = const []})
    : _classes = [...seed];

  final List<TimetableClass> _classes;
  final _changes = StreamController<List<TimetableClass>>.broadcast();
  int inputRevision = 0;

  List<TimetableClass> get values => _sorted(_classes);

  static List<TimetableClass> _sorted(List<TimetableClass> classes) =>
      List.unmodifiable(
        [...classes]..sort((left, right) {
          final byDay = weekDays
              .indexOf(left.dayOfWeek)
              .compareTo(weekDays.indexOf(right.dayOfWeek));
          if (byDay != 0) return byDay;
          final byStart = left.startMinute.compareTo(right.startMinute);
          return byStart != 0 ? byStart : left.id.compareTo(right.id);
        }),
      );

  @override
  Stream<List<TimetableClass>> watchClasses() => Stream.multi((controller) {
    final subscription = _changes.stream.listen(
      controller.add,
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
    controller.add(values);
  });

  @override
  Future<void> add(TimetableClass timetableClass) async {
    if (_classes.any((existing) => existing.id == timetableClass.id)) {
      throw StateError('Class ${timetableClass.id} already exists.');
    }
    _classes.add(timetableClass);
    _changed();
  }

  @override
  Future<void> update(TimetableClass timetableClass) async {
    final index = _indexOf(timetableClass.id);
    _classes[index] = timetableClass;
    _changed();
  }

  @override
  Future<void> delete(String classId) async {
    _classes.removeAt(_indexOf(classId));
    _changed();
  }

  int _indexOf(String classId) {
    final index = _classes.indexWhere((existing) => existing.id == classId);
    if (index == -1) {
      throw StateError('Class $classId does not exist.');
    }
    return index;
  }

  void _changed() {
    inputRevision++;
    _changes.add(values);
  }

  Future<void> close() => _changes.close();
}

/// In-memory [SettingsRepository] for tests. Emits defaults until the first
/// update, like a missing `settings/main` document.
final class FakeSettingsRepository implements SettingsRepository {
  FakeSettingsRepository({required this.now, UserSettings? seed})
    : _settings = seed;

  final DateTime Function() now;
  UserSettings? _settings;
  final _changes = StreamController<UserSettings>.broadcast();
  int inputRevision = 0;

  UserSettings get value =>
      _settings ?? UserSettings.defaults(updatedAt: now());

  @override
  Stream<UserSettings> watchSettings() => Stream.multi((controller) {
    final subscription = _changes.stream.listen(
      controller.add,
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
    controller.add(value);
  });

  @override
  Future<void> updateSettings(UserSettings settings) async {
    final previous = value;
    _settings = settings;
    if (previous.sessionMinutes != settings.sessionMinutes ||
        previous.breakMinutes != settings.breakMinutes ||
        previous.dailyLimitMinutes != settings.dailyLimitMinutes) {
      inputRevision++;
    }
    _changes.add(settings);
  }

  @override
  Future<void> editSettings(
    UserSettings Function(UserSettings current) change,
  ) => updateSettings(change(value));

  Future<void> close() => _changes.close();
}

/// In-memory [AvailabilityRepository] for tests (planner tests included).
/// Emits an empty weekly schedule until the first [updateWeekly].
final class FakeAvailabilityRepository implements AvailabilityRepository {
  FakeAvailabilityRepository({
    required this.now,
    StudyAvailability? weekly,
    Iterable<AvailabilityOverride> overrides = const [],
  }) : _weekly = weekly, // ignore: prefer_initializing_formals
       _overrides = {
         for (final override in overrides) override.localDate: override,
       };

  final DateTime Function() now;
  StudyAvailability? _weekly;
  final Map<LocalDate, AvailabilityOverride> _overrides;
  final _weeklyChanges = StreamController<StudyAvailability>.broadcast();
  final _overrideChanges = StreamController<void>.broadcast();
  int inputRevision = 0;

  StudyAvailability get weekly =>
      _weekly ?? StudyAvailability.empty(updatedAt: now());

  List<AvailabilityOverride> overridesBetween(
    LocalDate from,
    LocalDate until,
  ) => List.unmodifiable(
    _overrides.values
        .where(
          (override) =>
              !override.localDate.isBefore(from) &&
              override.localDate.isBefore(until),
        )
        .toList()
      ..sort((left, right) => left.localDate.compareTo(right.localDate)),
  );

  @override
  Stream<StudyAvailability> watchAvailability() => Stream.multi((controller) {
    final subscription = _weeklyChanges.stream.listen(
      controller.add,
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
    controller.add(weekly);
  });

  @override
  Stream<List<AvailabilityOverride>> watchOverrides({
    required LocalDate from,
    required LocalDate until,
  }) => Stream.multi((controller) {
    final subscription = _overrideChanges.stream.listen(
      (_) => controller.add(overridesBetween(from, until)),
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
    controller.add(overridesBetween(from, until));
  });

  @override
  Future<void> updateWeekly(StudyAvailability availability) async {
    _weekly = availability;
    inputRevision++;
    _weeklyChanges.add(availability);
  }

  @override
  Future<void> saveOverride(AvailabilityOverride override) async {
    _overrides[override.localDate] = override;
    inputRevision++;
    _overrideChanges.add(null);
  }

  @override
  Future<void> deleteOverride(LocalDate localDate) async {
    if (_overrides.remove(localDate) != null) {
      inputRevision++;
      _overrideChanges.add(null);
    }
  }

  Future<void> close() async {
    await _weeklyChanges.close();
    await _overrideChanges.close();
  }
}
