import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/features/auth/domain/auth_user.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/scanner/providers/scanner_providers.dart';

import '../auth/fake_auth_repository.dart';
import '../widgets/test_harness.dart';
import 'scanner_test_support.dart';

const _student = AuthUser(uid: 'student-1', email: 'one@example.test');

void main() {
  late FakeScanImageStore store;
  setUp(() => store = FakeScanImageStore());

  ProviderContainer watchCleanup(Stream<AuthUser?> auth) {
    final container = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith((ref) => auth),
        scanImageStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);
    container.listen(scanImageCleanupProvider, (_, _) {});
    return container;
  }

  test('waits until the signed-in account is known', () async {
    final auth = StreamController<AuthUser?>();
    addTearDown(auth.close);
    watchCleanup(auth.stream);
    await pumpEventQueue();
    expect(store.cleanups, isEmpty);

    auth.add(_student);
    await pumpEventQueue();
    expect(store.cleanups, ['student-1']);

    // The same account again, e.g. a refreshed token.
    auth.add(const AuthUser(uid: 'student-1', email: 'new@example.test'));
    await pumpEventQueue();
    expect(store.cleanups, ['student-1']);
  });

  test('deletes nothing when the account cannot be determined', () async {
    watchCleanup(Stream.error(StateError('auth unavailable')));
    await pumpEventQueue();

    expect(store.cleanups, isEmpty);
  });

  testWidgets('the app cleans up at start, without opening the scanner', (
    tester,
  ) async {
    await pumpStudyFlowApp(
      tester,
      auth: FakeAuthRepository(signedIn: _student),
      overrides: [scanImageStoreProvider.overrideWithValue(store)],
    );

    expect(store.cleanups, ['student-1']);
    expect(store.sweeps, isEmpty);
  });

  testWidgets('the app cleans up when it starts signed out', (tester) async {
    await pumpStudyFlowApp(
      tester,
      overrides: [scanImageStoreProvider.overrideWithValue(store)],
    );

    expect(store.cleanups, [null]);
  });
}
