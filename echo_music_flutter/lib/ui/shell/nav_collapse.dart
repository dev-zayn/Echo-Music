import 'package:flutter/widgets.dart';

/// Decides when the floating nav bar collapses into the small pill that
/// shows only the active tab, with the mini player beside it (port of
/// `FloatingTabBarScrollConnection` with `OnScrollDown` and the 20dp
/// threshold used by `FloatingNavigationToolbar`).
///
/// Scrolling down far enough collapses the bar; scrolling back up the same
/// distance, or tapping the collapsed pill ([expand]), brings it back.
class NavCollapseController extends ValueNotifier<bool> {
  NavCollapseController({this.threshold = 20, bool collapsed = false})
    : super(collapsed);

  /// Distance, in logical pixels, a scroll must travel in one direction to
  /// change the state.
  final double threshold;

  double _accumulated = 0;

  bool get isCollapsed => value;

  /// Feeds a scroll step. [delta] is positive when the content scrolls
  /// towards its end (the finger moves up) and negative towards its start.
  void onScrollDelta(double delta) {
    if (delta == 0 || delta.isNaN) return;
    // A change of direction starts counting again.
    if ((_accumulated > 0 && delta < 0) || (_accumulated < 0 && delta > 0)) {
      _accumulated = 0;
    }
    _accumulated += delta;
    if (_accumulated >= threshold && !value) {
      value = true;
      _accumulated = 0;
    } else if (_accumulated <= -threshold && value) {
      value = false;
      _accumulated = 0;
    }
  }

  /// Feeds a scroll step from a scrollable with [metrics]. Horizontal
  /// scrollables (carousels, pagers) and the overscroll of a bouncing list
  /// (pulled past an edge, then springing back) are ignored.
  void onScroll(ScrollMetrics metrics, double delta) {
    if (metrics.axis != Axis.vertical) return;
    if (metrics.hasContentDimensions && metrics.outOfRange) return;
    onScrollDelta(delta);
  }

  /// Handles a notification bubbling up from the tab content. Always returns
  /// false so the notification keeps bubbling.
  bool handleNotification(ScrollNotification notification) {
    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta;
      if (delta != null) onScroll(notification.metrics, delta);
    }
    return false;
  }

  void expand() {
    _accumulated = 0;
    value = false;
  }

  void collapse() {
    _accumulated = 0;
    value = true;
  }
}
