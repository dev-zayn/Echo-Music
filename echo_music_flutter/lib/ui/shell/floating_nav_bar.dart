import 'dart:ui';

import 'package:flutter/material.dart';

/// iOS-26-style floating pill navigation bar with a standalone circular
/// search tab (port of `AppFloatingNavBar` / `FloatingNavigationToolbar`).
///
/// [collapseProgress] morphs the bar into a single 64dp circle on the left
/// that shows only the active tab (0 = full bar, 1 = collapsed); tapping the
/// circle calls [onExpand] (pass it only while the bar is collapsed).
class FloatingNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onSearch;
  final bool searchSelected;
  final double collapseProgress;
  final VoidCallback? onExpand;

  const FloatingNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.onSearch,
    this.searchSelected = false,
    this.collapseProgress = 0,
    this.onExpand,
  });

  static const double height = 64;
  static const double _searchGap = 10;

  static const items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.explore_outlined, Icons.explore_rounded, 'Explore'),
    (Icons.library_music_outlined, Icons.library_music_rounded, 'Library'),
  ];

  IconData get _activeIcon => searchSelected
      ? Icons.search_rounded
      : items[currentIndex.clamp(0, items.length - 1)].$2;

  String get _activeLabel => searchSelected
      ? 'Search'
      : items[currentIndex.clamp(0, items.length - 1)].$3;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glassColor = scheme.surfaceContainerHigh.withValues(alpha: 0.72);
    final p = collapseProgress.clamp(0.0, 1.0);
    final morphing = p > 0;

    // One tree for every state, so nothing is rebuilt (and the selected
    // tab's highlight does not replay) when the bar starts or ends a morph:
    // the pill shrinks to a circle on the left while its tabs fade out and
    // the active tab's icon fades in; the search circle follows the pill's
    // edge and fades away.
    return LayoutBuilder(
      builder: (context, constraints) {
        final pillFull = (constraints.maxWidth - _searchGap - height).clamp(
          height,
          double.infinity,
        );
        final pillWidth = pillFull + (height - pillFull) * p;
        final expandedAlpha = (1 - p * 2.2).clamp(0.0, 1.0);
        final collapsedAlpha = ((p - 0.35) / 0.65).clamp(0.0, 1.0);
        return SizedBox(
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: pillWidth,
                child: _Glass(
                  color: glassColor,
                  radius: 32,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (expandedAlpha > 0)
                        IgnorePointer(
                          key: const ValueKey('tabs'),
                          ignoring: morphing,
                          child: Opacity(
                            opacity: expandedAlpha,
                            child: OverflowBox(
                              alignment: Alignment.centerLeft,
                              minWidth: pillFull,
                              maxWidth: pillFull,
                              child: _itemsRow(),
                            ),
                          ),
                        ),
                      if (collapsedAlpha > 0.01)
                        Opacity(
                          key: const ValueKey('active'),
                          opacity: collapsedAlpha,
                          child: Transform.scale(
                            scale: 0.78 + 0.22 * collapsedAlpha,
                            child: Semantics(
                              button: true,
                              label: '$_activeLabel, show navigation',
                              excludeSemantics: true,
                              child: InkWell(
                                // Only the collapsed circle takes the tap,
                                // so the hidden tabs never get it.
                                onTap: onExpand,
                                customBorder: const CircleBorder(),
                                child: Center(
                                  child: Icon(
                                    _activeIcon,
                                    size: 24,
                                    color: scheme.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (expandedAlpha > 0)
                Positioned(
                  left: pillWidth + _searchGap * (1 - p),
                  top: 0,
                  child: IgnorePointer(
                    ignoring: morphing,
                    child: Opacity(
                      opacity: expandedAlpha,
                      child: _searchButton(scheme, glassColor),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _itemsRow() => Row(
    children: [
      for (var i = 0; i < items.length; i++)
        Expanded(
          child: _NavItem(
            icon: items[i].$1,
            activeIcon: items[i].$2,
            label: items[i].$3,
            selected: !searchSelected && currentIndex == i,
            onTap: () => onTap(i),
          ),
        ),
    ],
  );

  Widget _searchButton(ColorScheme scheme, Color glassColor) => _Glass(
    color: searchSelected ? scheme.primary : glassColor,
    radius: 32,
    child: SizedBox(
      width: height,
      height: height,
      child: InkWell(
        onTap: onSearch,
        borderRadius: BorderRadius.circular(32),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        child: Icon(
          Icons.search_rounded,
          size: 28,
          color: searchSelected ? scheme.onPrimary : scheme.onSurface,
        ),
      ),
    ),
  );
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected
        ? scheme.onSurface
        : scheme.onSurfaceVariant.withValues(alpha: 0.8);
    final pill = scheme.surfaceContainerHighest;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(32),
      // The sliding pill is the tap feedback; the theme's grey splash and
      // highlight would flash over the glass on every tab switch.
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          // Fade the pill's own colour to zero alpha: lerping from
          // Colors.transparent (transparent black) passes through grey.
          color: pill.withValues(alpha: selected ? 0.9 : 0),
          borderRadius: BorderRadius.circular(26),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(selected ? activeIcon : icon, color: color, size: 24),
            if (selected) ...[
              const SizedBox(width: 6),
              // Fades out rather than overflowing on a narrow phone.
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: color, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Frosted glass container (the "liquid glass" look without RenderEffect).
class _Glass extends StatelessWidget {
  final Widget child;
  final Color color;
  final double radius;
  const _Glass({
    required this.child,
    required this.color,
    required this.radius,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.25),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Material(color: Colors.transparent, child: child),
        ),
      ),
    );
  }
}

/// Frosted glass surface for reuse elsewhere (mini player).
class GlassSurface extends StatelessWidget {
  final Widget child;
  final double radius;
  final Color? color;
  const GlassSurface({
    super.key,
    required this.child,
    this.radius = 24,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _Glass(
      color: color ?? scheme.surfaceContainerHigh.withValues(alpha: 0.72),
      radius: radius,
      child: child,
    );
  }
}
