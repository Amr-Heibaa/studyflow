import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import 'planner_providers.dart';
import 'planner_view_provider.dart';

/// Proposes a new plan when the accepted one is out of date or a session was
/// missed (SF-026). It only fills [plannerProposalProvider]; the accepted plan
/// changes when the student accepts. The planner tab keeps it running.
final adaptiveReplanProvider =
    NotifierProvider.autoDispose<AdaptiveReplanController, void>(
      AdaptiveReplanController.new,
    );

class AdaptiveReplanController extends Notifier<void> {
  /// The last situation a proposal was started for. Each one is proposed once,
  /// so a rejected or failed proposal cannot start an endless loop.
  Object? _proposedFor;
  bool _hasFailed = false; // The automatic proposal for it could not be made.
  bool _isReviewing = false;
  String? _uid;

  /// S17 opened: the student must accept exactly the plan they looked at, so
  /// no automatic proposal replaces it.
  void startReview() => _isReviewing = true;

  /// S17 closed: drops the proposal. A change made during the review is
  /// proposed now, unless the dropped proposal already included it.
  void endReview() {
    final dropped = ref.read(plannerProposalProvider).value;
    final view = ref.read(plannerViewProvider).value;
    if (dropped != null &&
        dropped.basedOnInputRevision == view?.state.inputRevision) {
      _proposedFor = _situation(view);
      _hasFailed = false;
    }
    ref.read(plannerProposalProvider.notifier).reject();
    _isReviewing = false;
    ref.invalidateSelf();
  }

  /// Back in the app: the connection drops in the background, so a proposal
  /// that failed is tried again.
  void retryFailed() {
    if (!_hasFailed) return;
    _hasFailed = false;
    _proposedFor = null;
    ref.invalidateSelf();
  }

  @override
  void build() {
    final ref = this.ref;
    final uid = ref.watch(currentUidProvider);
    if (uid != _uid) {
      // Nothing of the previous account applies to this one (D-044).
      _uid = uid;
      _proposedFor = null;
      _hasFailed = false;
      _isReviewing = false;
    }
    final situation = ref.watch(
      plannerViewProvider.select((view) => _situation(view.value)),
    );
    // A change during a generation or a save waits for it to finish.
    final isBusy = ref.watch(
      plannerProposalProvider.select((proposal) => proposal.isLoading),
    );
    if (situation == null ||
        isBusy ||
        _isReviewing ||
        situation == _proposedFor) {
      return;
    }
    // A provider may not change another one while it builds.
    scheduleMicrotask(() async {
      if (!ref.mounted || _isReviewing) return;
      _proposedFor = situation;
      final isProposed = await ref
          .read(plannerProposalProvider.notifier)
          .generate();
      if (uid == _uid) _hasFailed = !isProposed;
    });
  }

  /// Null when there is nothing to replan.
  static Object? _situation(PlannerView? view) =>
      view == null || !view.needsReplan || !view.setup.canGeneratePlan
      ? null
      : (
          inputRevision: view.state.inputRevision,
          planRevision: view.state.planRevision,
          missed: view.missedSessions.map((s) => s.id).join(','),
        );
}
