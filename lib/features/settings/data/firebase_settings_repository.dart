import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/services/firestore_date_codec.dart';
import '../../../core/utils/clock.dart';
import '../../../models/user_settings.dart';
import 'settings_repository.dart';

/// Reads and saves settings in Firestore.
class FirebaseSettingsRepository implements SettingsRepository {
  FirebaseSettingsRepository({
    required this._firestore,
    required this._uid,
    this._clock = const SystemClock(),
  });

  final FirebaseFirestore _firestore;
  final String _uid;
  final Clock _clock;

  static final neverSaved = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  /// The student's document.
  DocumentReference<Map<String, dynamic>> get _userRef =>
      _firestore.collection('users').doc(_uid);

  /// The settings document.
  DocumentReference<Map<String, dynamic>> get _settingsRef =>
      _userRef.collection('settings').doc('main');

  /// The planner state document.
  DocumentReference<Map<String, dynamic>> get _plannerRef =>
      _userRef.collection('plannerState').doc('current');

  /// Watches the student's settings.
  @override
  Stream<UserSettings> watchSettings() =>
      _settingsRef.snapshots().map((snapshot) {
        final data = snapshot.data();
        return data == null
            ? UserSettings.defaults(updatedAt: neverSaved)
            : UserSettings.fromMap(map: data, dateCodec: firestoreDateCodec);
      });

  /// Replaces all the settings.
  @override
  Future<void> updateSettings(UserSettings settings) {
    final stamped = settings.copyWith(updatedAt: _clock.now().toUtc());
    return _firestore.runTransaction((tx) async {
      final current = await tx.get(_settingsRef);
      final data = current.data();
      final previous = data == null
          ? null
          : UserSettings.fromMap(map: data, dateCodec: firestoreDateCodec);
      tx.set(_settingsRef, stamped.toMap(dateCodec: firestoreDateCodec));
      if (previous == null || affectsPlanning(previous, stamped)) {
        tx.update(_plannerRef, {'inputRevision': FieldValue.increment(1)});
      }
    });
  }

  /// Changes some settings and keeps the rest.
  @override
  Future<void> editSettings(
    UserSettings Function(UserSettings current) change,
  ) => _firestore.runTransaction((tx) async {
    final data = (await tx.get(_settingsRef)).data();
    final previous = data == null
        ? UserSettings.defaults(updatedAt: neverSaved)
        : UserSettings.fromMap(map: data, dateCodec: firestoreDateCodec);
    final next = change(previous).copyWith(updatedAt: _clock.now().toUtc());
    tx.set(_settingsRef, next.toMap(dateCodec: firestoreDateCodec));
    if (affectsPlanning(previous, next)) {
      tx.update(_plannerRef, {'inputRevision': FieldValue.increment(1)});
    }
  });

  /// Checks if a change affects the study plan.
  static bool affectsPlanning(UserSettings before, UserSettings after) =>
      before.sessionMinutes != after.sessionMinutes ||
      before.breakMinutes != after.breakMinutes ||
      before.dailyLimitMinutes != after.dailyLimitMinutes;
}
