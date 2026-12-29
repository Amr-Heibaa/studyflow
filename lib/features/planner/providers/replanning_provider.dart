import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import 'planner_providers.dart';
import 'planner_view_provider.dart';

/// Suggests a new plan when the data changes or a session is missed.
final adaptiveReplanProvider =
    NotifierProvider.autoDispose<AdaptiveReplanController, void>(
      AdaptiveReplanController.new,
    );

/// Decides when to suggest a new plan.
class AdaptiveReplanController extends Notifier<void> {
  /// The last change a plan was suggested for.
  Object? _proposedFor;

  /// The last try failed.
  bool _hasFailed = false;

  /// The review screen is open.
  bool _isReviewing = false;

  /// The student who is signed in.
  String? _uid;

  /// Called when the review screen opens.
  void startReview() => _isReviewing = true;

  /// Called when the review screen closes.
  void endReview() {
    final dropped = ref.read(plannerProposalProvider).value;
    final view = ref.read(plannerViewProvider).value;
    // Do not suggest the same plan again.
    if (dropped != null &&
        dropped.basedOnInputRevision == view?.state.inputRevision) {
      _proposedFor = _situation(view);
      _hasFailed = false;
    }
    ref.read(plannerProposalProvider.notifier).reject();
    _isReviewing = false;
    ref.invalidateSelf();
  }

  /// Tries again if the last plan failed.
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
    // Another student signed in, so start again.
    if (uid != _uid) {
      _uid = uid;
      _proposedFor = null;
      _hasFailed = false;
      _isReviewing = false;
    }
    // What changed, and if a plan is being made now.
    final situation = ref.watch(
      plannerViewProvider.select((view) => _situation(view.value)),
    );
    final isBusy = ref.watch(
      plannerProposalProvider.select((proposal) => proposal.isLoading),
    );
    // Stop if no new plan is needed now.
    if (situation == null ||
        isBusy ||
        _isReviewing ||
        situation == _proposedFor) {
      return;
    }
    // Generate the plan after this build ends.
    scheduleMicrotask(() async {
      if (!ref.mounted || _isReviewing) return;
      _proposedFor = situation;
      final isProposed = await ref
          .read(plannerProposalProvider.notifier)
          .generate();
      if (uid == _uid) _hasFailed = !isProposed;
    });
  }

  /// Null when no new plan is needed.
  static Object? _situation(PlannerView? view) =>
      view == null || !view.needsReplan || !view.setup.canGeneratePlan
      ? null
      : (
          inputRevision: view.state.inputRevision,
          planRevision: view.state.planRevision,
          missed: view.missedSessions.map((s) => s.id).join(','),
        );
}
