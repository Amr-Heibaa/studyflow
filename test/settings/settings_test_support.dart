import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/settings/data/settings_repository.dart';
import 'package:studyflow/features/settings/providers/settings_providers.dart';
import 'package:studyflow/models/models.dart';

import '../auth/fake_auth_repository.dart';
import '../models/calendar_fixtures.dart';

const settingsStudent = AuthUser(uid: 'uid-s', email: 'sara@example.test');

/// One student's `settings/main` whose reads and writes a test controls.
///
/// Like Firestore, an edit applies to the latest [stored] value, and the
/// stream reports it only when [report] runs (at once unless [holdReports]).
final class ControlledSettings implements SettingsRepository {
  ControlledSettings({UserSettings? seed})
    : stored = seed ?? buildUserSettings();

  UserSettings stored;
  int inputRevision = 0;

  /// Themes that reached storage, in order.
  final savedThemes = <ThemePreference>[];

  /// Edits started, in order. When [manual], a test finishes each one.
  final edits = <Completer<void>>[];
  bool manual = false;
  bool holdReports = false;
  Object? readError;
  bool readsWait = false;

  final _open = <MultiStreamController<UserSettings>>{};
  int get openReads => _open.length;

  @override
  Stream<UserSettings> watchSettings() => Stream.multi((controller) {
    _open.add(controller);
    controller.onCancel = () => _open.remove(controller);
    if (readsWait) return;
    final error = readError;
    error == null ? controller.add(stored) : controller.addError(error);
  });

  void report() {
    for (final controller in [..._open]) {
      controller.add(stored);
    }
  }

  @override
  Future<void> editSettings(
    UserSettings Function(UserSettings current) change,
  ) async {
    final edit = Completer<void>();
    edits.add(edit);
    if (!manual) edit.complete();
    await edit.future;
    final next = change(stored);
    if (next.sessionMinutes != stored.sessionMinutes ||
        next.breakMinutes != stored.breakMinutes ||
        next.dailyLimitMinutes != stored.dailyLimitMinutes) {
      inputRevision++;
    }
    stored = next;
    savedThemes.add(next.theme);
    if (!holdReports) report();
  }

  @override
  Future<void> updateSettings(UserSettings settings) =>
      editSettings((_) => settings);
}

/// Like production, there is no repository while nobody is signed in.
Override settingsOverride(ControlledSettings settings) =>
    settingsRepositoryProvider.overrideWith((ref) {
      if (ref.watch(currentUidProvider) == null) {
        throw StateError('No signed-in student.');
      }
      return settings;
    });

/// A signed-in container without automatic read retries.
Future<ProviderContainer> settingsContainer(ControlledSettings settings) async {
  final container = ProviderContainer(
    overrides: [
      authRepositoryProvider.overrideWithValue(
        FakeAuthRepository(signedIn: settingsStudent),
      ),
      settingsOverride(settings),
    ],
    retry: (_, _) => null,
  );
  addTearDown(container.dispose);
  container.listen(currentUidProvider, (_, _) {});
  await pumpEventQueue();
  return container;
}
