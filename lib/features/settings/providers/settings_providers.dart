import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/firebase_bootstrap.dart';
import '../../../core/utils/account_data.dart';
import '../../../models/user_settings.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/firebase_settings_repository.dart';
import '../data/settings_repository.dart';

/// The signed-in student's [SettingsRepository] (SF-015). Watches
/// [currentUidProvider], so it is rebuilt for another account. The settings
/// screen (S25) arrives with SF-023. Tests override it with a fake.
final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) {
    throw StateError('Settings need a signed-in student.');
  }
  return FirebaseSettingsRepository(
    firestore: ref.watch(firestoreProvider),
    uid: uid,
  );
});

/// One account's settings stream (SFP-48). Invalidate it to retry a read.
final userSettingsOf = StreamProvider.autoDispose
    .family<UserSettings, SettingsRepository>(
      (ref, repository) => repository.watchSettings(),
    );

/// The student's settings; defaults while the document does not exist.
final userSettingsProvider = Provider.autoDispose<AsyncValue<UserSettings>>(
  (ref) =>
      watchAccountData(ref, settingsRepositoryProvider, userSettingsOf.call),
);
