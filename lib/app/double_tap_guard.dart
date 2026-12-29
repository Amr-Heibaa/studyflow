import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Stops a double tap from pressing a button on the next page.
class DoubleTapGuard extends StatefulWidget {
  const DoubleTapGuard({required this.page, required this.child, super.key});

  final Object page;
  final Widget child;

  @override
  State<DoubleTapGuard> createState() => _DoubleTapGuardState();
}

class _DoubleTapGuardState extends State<DoubleTapGuard> {
  late final _recognizer = _ClaimTapRecognizer(_remember);
  Timer? _expiry;

  ({Object page, Offset position})? _last;

  final _landedOn = <int, Object>{};

  @override
  void dispose() {
    _expiry?.cancel();
    _recognizer.dispose();
    super.dispose();
  }

  /// Saves where and when the last tap happened.
  void _remember(Object page, Offset position) {
    _last = (page: page, position: position);
    _expiry?.cancel();
    _expiry = Timer(kDoubleTapTimeout, () => _last = null);
  }

  /// Checks if a new tap is part of a double tap.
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

  /// Forgets or records the tap when the finger lifts.
  void _onUp(PointerUpEvent event) {
    final page = _landedOn.remove(event.pointer);
    if (page != null) {
      _remember(page, event.position);
    } else {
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

/// Takes the second tap so no button gets it.
class _ClaimTapRecognizer extends PrimaryPointerGestureRecognizer {
  _ClaimTapRecognizer(this.onClaimed) : super(deadline: kLongPressTimeout);

  final void Function(Object page, Offset position) onClaimed;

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
