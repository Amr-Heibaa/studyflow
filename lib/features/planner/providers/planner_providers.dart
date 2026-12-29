import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/firebase_bootstrap.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/account_data.dart';
import '../../../models/planner_state.dart';
import '../../../models/study_session.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/firebase_planner_repository.dart';
import '../data/planner_repository_failure.dart';
import '../domain/planner_repository.dart';
import '../domain/time_slot.dart';

typedef PlannerRepositoryFactory = PlannerProposalRepository Function(
  String uid,
);
typedef PlannerSessionWindow = ({DateTime from, DateTime to});

// Disables automatic provider retries.
Duration? _noRetry(int count, Object error) => null;

final plannerClockProvider = Provider<Clock>((ref) => const SystemClock());

final plannerRepositoryFactoryProvider = Provider<PlannerRepositoryFactory>((
  ref,
) {
  final firestore = ref.watch(firestoreProvider);
  final clock = ref.watch(plannerClockProvider);
  return (uid) =>
      FirebasePlannerRepository(firestore: firestore, uid: uid, clock: clock);
});

/// Scopes planner data to the signed-in account.
final plannerRepositoryProvider = Provider<PlannerProposalRepository>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) {
    throw const PlannerRepositoryFailure('Sign in to use the planner.');
  }
  return ref.watch(plannerRepositoryFactoryProvider)(uid);
});

/// Account and UTC window together form the stream identity (D-044).
typedef PlannerSessionsQuery = ({
  PlannerProposalRepository repository,
  PlannerSessionWindow window,
});

final studySessionsOf = StreamProvider.autoDispose
    .family<List<StudySession>, PlannerSessionsQuery>(
      (ref, query) => query.repository.watchSessions(
        from: query.window.from,
        to: query.window.to,
      ),
      retry: _noRetry,
    );

final studySessionsProvider = Provider.autoDispose
    .family<AsyncValue<List<StudySession>>, PlannerSessionWindow>(
      (ref, window) => watchAccountData(
        ref,
        plannerRepositoryProvider,
        (repository) =>
            studySessionsOf((repository: repository, window: window)),
      ),
    );

final plannerStateOf = StreamProvider.autoDispose
    .family<PlannerState, PlannerProposalRepository>(
      (ref, repository) => repository.watchPlannerState(),
      retry: _noRetry,
    );

final plannerStateProvider = Provider.autoDispose<AsyncValue<PlannerState>>(
  (ref) =>
      watchAccountData(ref, plannerRepositoryProvider, plannerStateOf.call),
);

/// Keeps proposals transient; rejecting one never writes data.
final plannerProposalProvider =
    NotifierProvider.autoDispose<
      PlannerProposalController,
      AsyncValue<PlanProposal?>
    >(PlannerProposalController.new, retry: _noRetry);

class PlannerProposalController extends Notifier<AsyncValue<PlanProposal?>> {
  int _generation = 0;

  @override
  AsyncValue<PlanProposal?> build() {
    ref.watch(currentUidProvider);
    _generation++;
    return const AsyncData(null);
  }

  // Requests a new plan proposal.
  Future<bool> generate() =>
      _run((repository) => repository.generateProposal());

  // Accepts the current proposal.
  Future<bool> accept() {
    if (state.isLoading) return Future.value(false);
    final proposal = state.value;
    if (proposal == null) return Future.value(false);
    return _run((repository) async {
      await repository.acceptPlan(proposal);
      return null;
    });
  }

  // Discards the proposal without writing data.
  void reject() {
    if (!state.isLoading) state = const AsyncData(null);
  }

  // Requests a manual session move.
  Future<bool> moveSession({
    required String sessionId,
    required TimeSlot newSlot,
  }) => _run((repository) async {
    await repository.moveSession(sessionId: sessionId, newSlot: newSlot);
    return null;
  });

  /// Same account/repository and late-result guard as move/accept.
  Future<bool> unpinSession({required String sessionId}) =>
      _run((repository) async {
        await repository.unpinSession(sessionId: sessionId);
        return null;
      });

  // Runs a planner action and reports its result.
  Future<bool> _run(
    Future<PlanProposal?> Function(PlannerProposalRepository) action,
  ) async {
    if (state.isLoading) return false;
    final ref = this.ref;
    final generation = _generation;
    state = const AsyncLoading();
    try {
      final repository = ref.read(plannerRepositoryProvider);
      final value = await action(repository);
      if (!ref.mounted || generation != _generation) return false;
      state = AsyncData(value);
      return true;
    } catch (error, stack) {
      if (ref.mounted && generation == _generation) {
        state = AsyncError(error, stack);
      }
      return false;
    }
  }
}
