import 'package:flutter/material.dart';

import '../../playback/media_metadata.dart';
import '../../playback/player_controller.dart';
import '../player/full_player.dart';
import '../player/mini_player.dart';
import '../screens/explore_screen.dart';
import '../screens/home_screen.dart';
import '../screens/library_screen.dart';
import '../screens/search_screen.dart';
import 'app_navigator.dart';
import 'floating_nav_bar.dart';
import 'nav_collapse.dart';

/// Root layout: tab navigators + floating nav bar + mini player + the
/// expandable full-screen player overlay.
///
/// Scrolling a tab's content down collapses the nav bar into a small pill on
/// the left showing the active tab, and the mini player drops down beside it
/// (port of the scroll-collapsing `FloatingNavigationToolbar`). Scrolling up
/// or tapping the pill brings the bar back.
class MainShell extends StatefulWidget {
  final int initialTab;
  const MainShell({super.key, this.initialTab = 0});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with TickerProviderStateMixin {
  late final AnimationController _playerAnim;
  late final AnimationController _navAnim;
  final _navCollapse = NavCollapseController();
  double _dragStart = 0;

  static const double navBarHeight = FloatingNavBar.height;
  static const double miniPlayerHeight = 64;

  /// Gap between the mini player and the nav bar, stacked or side by side.
  static const double _chromeGap = 8;

  /// The nav bar and mini player stay a centred floating cluster in wide
  /// (landscape, tablet, desktop) windows, as the toolbar's 480dp cap.
  static const double _maxChromeWidth = 480;

  @override
  void initState() {
    super.initState();
    AppNavigator.currentTab.value = widget.initialTab;
    _playerAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _navAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _navCollapse.addListener(_onNavCollapseChanged);
    AppNavigator.playerExpanded.addListener(_onPlayerExpandedChanged);
    AppNavigator.currentTab.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    // A tab opened another way (e.g. Explore's search pill) starts unscrolled.
    _navCollapse.expand();
    setState(() {});
  }

  // Only the bottom chrome follows the collapse (through [_navAnim]); the
  // tab content is not rebuilt while scrolling.
  void _onNavCollapseChanged() {
    final collapsed = _navCollapse.isCollapsed;
    _navAnim.animateTo(
      collapsed ? 1 : 0,
      duration: Duration(milliseconds: collapsed ? 190 : 230),
      curve: Curves.fastOutSlowIn,
    );
  }

  void _onPlayerExpandedChanged() {
    if (AppNavigator.playerExpanded.value) {
      _playerAnim.animateTo(1, curve: Curves.easeOutCubic);
    } else {
      _playerAnim.animateTo(0, curve: Curves.easeInCubic);
    }
  }

  @override
  void dispose() {
    AppNavigator.playerExpanded.removeListener(_onPlayerExpandedChanged);
    AppNavigator.currentTab.removeListener(_onTabChanged);
    _navCollapse.removeListener(_onNavCollapseChanged);
    _navCollapse.dispose();
    _playerAnim.dispose();
    _navAnim.dispose();
    super.dispose();
  }

  void _onTab(int i) {
    if (AppNavigator.currentTab.value == i) {
      AppNavigator.popToRoot();
    } else {
      FocusManager.instance.primaryFocus?.unfocus();
      AppNavigator.currentTab.value = i;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tab = AppNavigator.currentTab.value;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (AppNavigator.playerExpanded.value) {
          AppNavigator.closePlayer();
          return;
        }
        // maybePop so a tab's root screen can take the back press itself
        // (the search page closing its suggestions or results).
        AppNavigator.tabKeys[tab].currentState?.maybePop();
      },
      child: Scaffold(
        extendBody: true,
        body: ValueListenableBuilder<MediaMetadata?>(
          valueListenable: player.handler.currentMetadata,
          builder: (context, meta, _) {
            final hasPlayer = meta != null;
            final reserved =
                navBarHeight +
                24 +
                (hasPlayer ? miniPlayerHeight + 8 : 0) +
                bottomInset;
            return Stack(
              children: [
                // Tab content; padding so lists scroll past the floating bars.
                MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    padding: MediaQuery.paddingOf(context)
                        .copyWith(bottom: reserved),
                    viewPadding: MediaQuery.viewPaddingOf(context)
                        .copyWith(bottom: reserved),
                  ),
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _navCollapse.handleNotification,
                    child: IndexedStack(
                      index: tab,
                      children: [
                        _TabNavigator(
                          navKey: AppNavigator.tabKeys[0],
                          child: const HomeScreen(),
                        ),
                        _TabNavigator(
                          navKey: AppNavigator.tabKeys[1],
                          child: const ExploreScreen(),
                        ),
                        _TabNavigator(
                          navKey: AppNavigator.tabKeys[2],
                          child: const LibraryScreen(),
                        ),
                        _TabNavigator(
                          navKey: AppNavigator.tabKeys[3],
                          child: const SearchScreen(),
                        ),
                      ],
                    ),
                  ),
                ),
                // Bottom chrome: mini player + nav bar.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: AnimatedBuilder(
                    animation: _playerAnim,
                    builder: (context, child) => Opacity(
                      opacity: (1 - _playerAnim.value * 2).clamp(0, 1),
                      child: IgnorePointer(
                        ignoring: _playerAnim.value > 0.3,
                        child: child,
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomInset + 12),
                      child: Center(
                        heightFactor: 1,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: _maxChromeWidth,
                          ),
                          child: AnimatedBuilder(
                            animation: _navAnim,
                            builder: (context, _) =>
                                _bottomChrome(tab, hasPlayer, _navAnim.value),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Full player overlay.
                if (hasPlayer)
                  AnimatedBuilder(
                    animation: _playerAnim,
                    builder: (context, child) {
                      final v = _playerAnim.value;
                      if (v == 0) return const SizedBox.shrink();
                      return Positioned(
                        left: 0,
                        right: 0,
                        top: screenHeight * (1 - v),
                        height: screenHeight,
                        child: Opacity(opacity: v.clamp(0, 1), child: child),
                      );
                    },
                    child: GestureDetector(
                      onVerticalDragStart: (d) =>
                          _dragStart = d.globalPosition.dy,
                      onVerticalDragUpdate: (d) {
                        final delta =
                            (d.globalPosition.dy - _dragStart) / screenHeight;
                        if (delta > 0) {
                          _playerAnim.value = (1 - delta).clamp(0, 1);
                        }
                      },
                      onVerticalDragEnd: (d) {
                        final fling =
                            d.primaryVelocity != null &&
                            d.primaryVelocity! > 600;
                        if (fling || _playerAnim.value < 0.7) {
                          AppNavigator.playerExpanded.value = false;
                          _playerAnim.animateTo(0, curve: Curves.easeInCubic);
                        } else {
                          _playerAnim.animateTo(1, curve: Curves.easeOutCubic);
                        }
                      },
                      child: const FullPlayer(),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Mini player + nav bar. [t] runs from 0 (mini player above the full nav
  /// bar) to 1 (nav bar collapsed to a circle, mini player beside it).
  Widget _bottomChrome(int tab, bool hasPlayer, double t) {
    final collapsed = _navCollapse.isCollapsed;
    final stackedHeight = miniPlayerHeight + _chromeGap + navBarHeight;
    final height = hasPlayer
        ? stackedHeight + (navBarHeight - stackedHeight) * t
        : navBarHeight;
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          if (hasPlayer)
            Positioned(
              top: 0,
              left: (navBarHeight + _chromeGap) * t,
              right: 0,
              height: miniPlayerHeight,
              child: MiniPlayer(
                height: miniPlayerHeight,
                onTap: AppNavigator.openPlayer,
                onDragUp: AppNavigator.openPlayer,
              ),
            ),
          // Drawn after the mini player so the collapsed pill sits on top
          // and gets its taps.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: navBarHeight,
            child: FloatingNavBar(
              currentIndex: tab,
              searchSelected: tab == 3,
              onTap: _onTab,
              onSearch: () => _onTab(3),
              collapseProgress: t,
              onExpand: collapsed ? _navCollapse.expand : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _TabNavigator extends StatelessWidget {
  final GlobalKey<NavigatorState> navKey;
  final Widget child;
  const _TabNavigator({required this.navKey, required this.child});

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: navKey,
      onGenerateRoute: (settings) =>
          MaterialPageRoute(builder: (_) => child, settings: settings),
    );
  }
}
