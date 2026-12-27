import 'package:flutter/material.dart';

import '../../theme/lockout_colors.dart';
import '../house/nv_app_navigation.dart';

/// Floating pill navigation bar (Main.dc.html `.nav`).
///
/// Sits 24dp in from each side and 22dp above the bottom safe area. Inactive
/// tabs are 48dp icon circles; the active tab is a primary pill with its icon
/// and label. Screens add [reservedHeight] of bottom padding to their
/// scrollables so content can scroll behind the bar and still be reachable.
class PvNavBar extends StatelessWidget {
  const PvNavBar({
    super.key,
    required this.tabs,
    required this.currentIndex,
    required this.onTap,
  });

  final List<NavTabDef> tabs;
  final int currentIndex;
  final ValueChanged<int> onTap;

  /// Bar 68 + bottom inset 22 + gap. Excludes the device's bottom safe area.
  static const double reservedHeight = 112;

  static const double _barHeight = 68;
  static const double _sideInset = 24;
  static const double _bottomInset = 22;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        _sideInset,
        0,
        _sideInset,
        _bottomInset + bottom,
      ),
      child: Container(
        height: _barHeight,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(34),
          border: Border.all(color: c.hairline),
          boxShadow: [
            for (final s in c.shadow)
              BoxShadow(
                // Main.dc.html `.nav`: 0 14px 34px at .18 (card shadow is .10).
                color: s.color.withValues(alpha: (s.color.a * 1.8).clamp(0, 1)),
                blurRadius: 34,
                offset: const Offset(0, 14),
              ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < tabs.length; i++)
              if (i == currentIndex)
                Flexible(
                  child: _ActiveTab(
                    tab: tabs[i],
                    reduced: reduced,
                    onTap: () => onTap(i),
                  ),
                )
              else
                _InactiveTab(tab: tabs[i], onTap: () => onTap(i)),
          ],
        ),
      ),
    );
  }
}

class _InactiveTab extends StatelessWidget {
  const _InactiveTab({required this.tab, required this.onTap});

  final NavTabDef tab;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    return Semantics(
      button: true,
      selected: false,
      label: tab.label,
      excludeSemantics: true,
      child: Material(
        color: c.track,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(tab.icon, size: 22, color: c.muted),
          ),
        ),
      ),
    );
  }
}

const _pill = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(24)),
);

class _ActiveTab extends StatelessWidget {
  const _ActiveTab({
    required this.tab,
    required this.reduced,
    required this.onTap,
  });

  final NavTabDef tab;
  final bool reduced;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = LockoutColors.of(context);
    final style = Theme.of(context)
        .textTheme
        .labelLarge!
        .copyWith(color: c.onPrimary, fontSize: 14, fontWeight: FontWeight.w700);
    return Semantics(
      button: true,
      selected: true,
      label: tab.label,
      excludeSemantics: true,
      child: AnimatedSize(
        duration: reduced ? Duration.zero : const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        child: Material(
          color: c.primary,
          shape: _pill,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            customBorder: _pill,
            child: SizedBox(
              height: 48,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 18, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(tab.selectedIcon, size: 20, color: c.onPrimary),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        tab.label,
                        style: style,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        softWrap: false,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
