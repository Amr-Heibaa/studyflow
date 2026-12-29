import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import 'settings_providers.dart';

/// Gives the sheet its controller.
final studyPreferencesControllerProvider =
    NotifierProvider.autoDispose<StudyPreferencesController, AsyncValue<void>>(
      StudyPreferencesController.new,
    );

/// Saves the study preferences.
class StudyPreferencesController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() {
    ref.watch(currentUidProvider);
    return const AsyncData(null);
  }

  /// Saves the changed values and returns true if it worked.
  Future<bool> save({
    int? sessionMinutes,
    int? breakMinutes,
    int? dailyLimitMinutes,
  }) async {
    if (state.isLoading) return false;
    if (sessionMinutes == null &&
        breakMinutes == null &&
        dailyLimitMinutes == null) {
      return true;
    }
    state = const AsyncLoading();
    final ref = this.ref;
    final link = ref.keepAlive();
    try {
      await ref
          .read(settingsRepositoryProvider)
          .editSettings(
            (current) => current.copyWith(
              sessionMinutes: sessionMinutes,
              breakMinutes: breakMinutes,
              dailyLimitMinutes: dailyLimitMinutes,
            ),
          );
      if (ref.mounted) state = const AsyncData(null);
      return true;
    } catch (error, stack) {
      if (ref.mounted) state = AsyncError(error, stack);
      return false;
    } finally {
      link.close();
    }
  }
}
