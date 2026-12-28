import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps a double tap that began on one [page] from pressing the next one.
///
/// A tab switch pushes no route: the first tap of a double tap on a shortcut
/// switches the tab, and one frame later the second tap would press whatever
/// the new tab shows at that point, for example "Generate plan" (D-054).
///
/// Nothing is blocked. Only a finger that lands within Flutter's own double-tap
/// time and distance of a tap on another page is watched, and only if it lifts
/// again as a tap does the guard win it in the gesture arena. Scrolls, long
/// presses, taps elsewhere and screen-reader actions reach the page as usual.
class DoubleTapGuard extends StatefulWidget {
  const DoubleTapGuard({required this.page, required this.child, super.key});

  /// Identifies what [child] shows now.
  final Object page;
  final Widget child;

  @override
  State<DoubleTapGuard> createState() => _DoubleTapGuardState();
}

class _DoubleTapGuardState extends State<DoubleTapGuard> {
  late final _recognizer = _ClaimTapRecognizer(_remember);
  Timer? _expiry;

  /// The last tap: where it was, and the page its double tap began on.
  ({Object page, Offset position})? _last;

  /// The page each finger landed on, for fingers that are not watched.
  final _landedOn = <int, Object>{};

  @override
  void dispose() {
    _expiry?.cancel();
    _recognizer.dispose();
    super.dispose();
  }

  void _remember(Object page, Offset position) {
    _last = (page: page, position: position);
    _expiry?.cancel();
    _expiry = Timer(kDoubleTapTimeout, () => _last = null);
  }

  void _onDown(PointerDownEvent event) {
    final last = _last;
    if (last == null ||
        last.page == widget.page ||
        (event.position - last.position).distance > kDoubleTapSlop) {
      _landedOn[event.pointer] = widget.page;
      return;
    }
    _recognizer
      ..page = last.page
      ..addPointer(event);
  }

  void _onUp(PointerUpEvent event) {
    final page = _landedOn.remove(event.pointer);
    if (page != null) {
      _remember(page, event.position);
    } else {
      // A watched finger ends the series, unless the recognizer, which is
      // called after this, claims its tap.
      _last = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    _recognizer.gestureSettings = MediaQuery.maybeGestureSettingsOf(context);
    return Listener(
      onPointerDown: _onDown,
      onPointerUp: _onUp,
      onPointerCancel: (event) => _landedOn.remove(event.pointer),
      child: widget.child,
    );
  }
}

/// Wins the arena when its finger lifts as a tap, so no button under it does.
/// It gives up when the finger moves or stays down as long as a long press.
class _ClaimTapRecognizer extends PrimaryPointerGestureRecognizer {
  _ClaimTapRecognizer(this.onClaimed) : super(deadline: kLongPressTimeout);

  final void Function(Object page, Offset position) onClaimed;

  /// The page the double tap began on. A third or fourth quick tap still
  /// belongs to the same series.
  late Object page;

  @override
  void handlePrimaryPointer(PointerEvent event) {
    if (event is! PointerUpEvent) return;
    resolvePointer(event.pointer, GestureDisposition.accepted);
    onClaimed(page, event.position);
  }

  @override
  void didExceedDeadline() =>
      resolvePointer(primaryPointer!, GestureDisposition.rejected);

  @override
  String get debugDescription => 'double tap guard';
}
