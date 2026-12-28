// SFP-62: drafts stay with their account, through the real providers and SQLite.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyflow/core/services/local_database.dart';
import 'package:studyflow/features/auth/providers/auth_providers.dart';
import 'package:studyflow/features/tasks/data/task_draft_failure.dart';
import 'package:studyflow/features/tasks/data/task_draft_repository.dart';
import 'package:studyflow/features/tasks/domain/task_draft.dart';
import 'package:studyflow/features/tasks/providers/task_draft_providers.dart';

import '../tasks/task_draft_test_support.dart';

class _Uid extends Notifier<String?> {
  @override
  String? build() => 'a';
  void set(String? value) => state = value;
}

final _uid = NotifierProvider<_Uid, String?>(_Uid.new);

void main() {
  late List<AsyncValue<List<TaskDraft>>> seen;

  ProviderContainer start(LocalDatabase database) {
    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWith((ref) => ref.watch(_uid)),
        localDatabaseProvider.overrideWithValue(database),
      ],
    );
    addTearDown(container.dispose);
    seen = [];
    container.listen(
      taskDraftsProvider,
      (_, next) => seen.add(next),
      fireImmediately: true,
    );
    container.listen(taskDraftControllerProvider, (_, _) {});
    return container;
  }

  Future<List<String>> titles(ProviderContainer container) async {
    await pumpEventQueue();
    return [
      for (final draft in container.read(taskDraftsProvider).requireValue)
        draft.title,
    ];
  }

  TaskDraftController controller(ProviderContainer container) =>
      container.read(taskDraftControllerProvider.notifier);

  test('A, logout, B, A: each account finds only its own drafts', () async {
    final container = start(memoryDatabase());
    await controller(container).add(id: '1', title: 'Draft of A', notes: '');
    expect(await titles(container), ['Draft of A']);

    seen.clear();
    container.read(_uid.notifier).set(null);
    await pumpEventQueue();
    final signedOut = container.read(taskDraftsProvider);
    expect(signedOut.hasError, isTrue);
    expect(signedOut.hasValue, isFalse);

    container.read(_uid.notifier).set('b');
    expect(await titles(container), isEmpty);
    await controller(container).add(id: '2', title: 'Draft of B', notes: '');
    expect(await titles(container), ['Draft of B']);
    // Not even while loading.
    for (final state in seen) {
      expect(
        state.value?.map((draft) => draft.title) ?? const [],
        isNot(contains('Draft of A')),
      );
    }

    container.read(_uid.notifier).set('a');
    expect(await titles(container), ['Draft of A']);
  });

  test('A directly to B never shows a draft of A', () async {
    final container = start(memoryDatabase());
    await controller(container).add(id: '1', title: 'Draft of A', notes: '');
    await titles(container);
    seen.clear();
    container.read(_uid.notifier).set('b');
    expect(await titles(container), isEmpty);
    expect(seen.where((state) => state.value?.isNotEmpty ?? false), isEmpty);
  });

  test('B cannot change or delete a draft of A', () async {
    final container = start(memoryDatabase());
    await controller(container).add(id: '1', title: 'Draft of A', notes: '');
    await pumpEventQueue();
    final ofA = container.read(taskDraftsProvider).requireValue.single;

    container.read(_uid.notifier).set('b');
    await pumpEventQueue();
    for (final failure in [
      await controller(container).edit(ofA, title: 'Taken', notes: ''),
      await controller(container).delete(ofA.id),
    ]) {
      expect(failure?.code, TaskDraftError.notFound);
    }
    container.read(_uid.notifier).set('a');
    expect(await titles(container), ['Draft of A']);
  });

  for (final failing in [true, false]) {
    test('B sees nothing of A while its own read '
        '${failing ? 'fails' : 'waits'}', () async {
      final ofA = FakeTaskDraftRepository()..stored.add(buildDraft());
      final ofB = FakeTaskDraftRepository()..reads = Completer();
      final container = ProviderContainer(
        overrides: [
          currentUidProvider.overrideWith((ref) => ref.watch(_uid)),
          taskDraftRepositoryProvider.overrideWith(
            (ref) => ref.watch(currentUidProvider) == 'a' ? ofA : ofB,
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(taskDraftsProvider, (_, _) {});
      expect(await titles(container), ['Essay outline']);

      container.read(_uid.notifier).set('b');
      await pumpEventQueue(); // B's read has started.
      if (failing) {
        ofB.reads!.completeError(
          const TaskDraftFailure(TaskDraftError.storage),
        );
      }
      await pumpEventQueue();
      final state = container.read(taskDraftsProvider);
      expect(state.hasValue, isFalse);
      expect(state.hasError, failing);
      expect(state.isLoading, !failing);
    });
  }

  test('nothing is written after a logout', () async {
    final container = start(memoryDatabase());
    container.read(_uid.notifier).set(null);
    await pumpEventQueue();
    final failure = await controller(container)
        .add(id: '1', title: 'Late', notes: '');
    expect(failure?.code, TaskDraftError.signedOut);
  });

  test('a save that ends after the switch stays with its account', () async {
    final slow = _SlowDrafts();
    final container = ProviderContainer(
      overrides: [
        currentUidProvider.overrideWith((ref) => ref.watch(_uid)),
        taskDraftRepositoryProvider.overrideWith(
          (ref) => ref.watch(currentUidProvider) == 'a' ? slow : _SlowDrafts(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(taskDraftsProvider, (_, _) {});
    container.listen(taskDraftControllerProvider, (_, _) {});

    final save = controller(container)
        .add(id: '1', title: 'Draft of A', notes: '');
    // A second tap while the first save runs writes nothing.
    await controller(container).add(id: '2', title: 'Twice', notes: '');
    container.read(_uid.notifier).set('b');
    await pumpEventQueue();
    slow.gate.complete();
    expect(await save, isNull);
    expect(slow.stored.single.title, 'Draft of A');
    expect(await titles(container), isEmpty);
    expect(container.read(taskDraftControllerProvider).isLoading, isFalse);
  });
}

class _SlowDrafts implements TaskDraftRepository {
  final gate = Completer<void>();
  final stored = <TaskDraft>[];

  @override
  Future<List<TaskDraft>> list() async => [...stored];

  @override
  Future<void> add(TaskDraft draft) async {
    await gate.future;
    stored.add(draft);
  }

  @override
  Future<void> update(TaskDraft draft) async {}

  @override
  Future<void> delete(String draftId) async {}
}
