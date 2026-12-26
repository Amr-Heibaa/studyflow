import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import 'settings_providers.dart';

/// Saves session, break and daily-limit minutes from S25 (SF-023) and holds
/// the last save's state.
final studyPreferencesControllerProvider =
    NotifierProvider.autoDispose<StudyPreferencesController, AsyncValue<void>>(
      StudyPreferencesController.new,
    );

class StudyPreferencesController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() {
    ref.watch(currentUidProvider);
    return const AsyncData(null);
  }

  /// Saves the given minutes; null keeps the stored value. The repository
  /// bumps the planning revision when a value really changes (D-029 f).
  /// Returns whether the save succeeded.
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
    final ref = this.ref; // Unmounted once the account changes.
    // A sheet reopened during the save sees it and cannot start another one.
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
