import 'package:flutter/material.dart';
import '../theme/accents.dart';
import '../screens/records_screen.dart';
import '../tutorial/tutorial_ids.dart';
import '../tutorial/tutorial_targets.dart';
import 'main_menu_sheet.dart';
import 'main_shell.dart';

class MainTabBar extends StatefulWidget {
  static const double barHeight = 64;

  final MainScreen current;
  final PageController? pageController;
  final void Function(MainScreen target)? onTabTap;
  final bool transparentBg;
  const MainTabBar({
    super.key,
    required this.current,
    this.pageController,
    this.onTabTap,
    this.transparentBg = false,
  });

  @override
  State<MainTabBar> createState() => _MainTabBarState();
}

class _MainTabBarState extends State<MainTabBar> {
  static const _snapDuration = Duration(milliseconds: 170);
  double? _dragPosition;
  bool _trackingDrag = false;
  int _dragSequence = 0;

  static const List<MainScreen> _order = [
    MainScreen.records,
    MainScreen.budget,
    MainScreen.accounts,
    MainScreen.dashboard,
    MainScreen.bills,
    MainScreen.categories,
    MainScreen.goals,
  ];

  String _shortLabel(MainScreen s) {
    switch (s) {
      case MainScreen.records:
        return 'Records';
      case MainScreen.budget:
        return 'Budget';
      case MainScreen.accounts:
        return 'Sources';
      case MainScreen.dashboard:
        return 'Expenses';
      case MainScreen.bills:
        return 'Bills';
      case MainScreen.categories:
        return 'Tags';
      case MainScreen.goals:
        return 'Goals';
    }
  }

  IconData _idleIcon(MainScreen s) {
    switch (s) {
      case MainScreen.records:
        return Icons.history;
      case MainScreen.budget:
        return Icons.pie_chart_outline;
      case MainScreen.accounts:
        return Icons.account_balance_wallet_outlined;
      case MainScreen.dashboard:
        return Icons.shopping_bag_outlined;
      case MainScreen.bills:
        return Icons.receipt_long;
      case MainScreen.categories:
        return Icons.category_outlined;
      case MainScreen.goals:
        return Icons.flag_outlined;
    }
  }

  Color _color(MainScreen s) => MainScreenChrome.of(s).color;

  void _updateDrag(double x, double width) {
    if (width <= 0) return;
    if (MainShell.maybeOf(context)?.pagesLocked ?? false) return;
    final fromStart = Directionality.of(context) == TextDirection.rtl
        ? width - x
        : x;
    final position = (fromStart / width * _order.length - 0.5).clamp(
      0.0,
      _order.length - 1.0,
    );
    if (!_trackingDrag) _dragSequence++;
    if (position == _dragPosition && _trackingDrag) return;
    setState(() {
      _trackingDrag = true;
      _dragPosition = position;
    });
    if (widget.onTabTap == null) MainShell.maybeOf(context)?.slideTo(position);
  }

  void _cancelDrag() {
    if (_dragPosition == null) return;
    if (_trackingDrag && widget.onTabTap == null) {
      MainShell.maybeOf(context)?.endSlide(widget.current);
    }
    _dragSequence++;
    setState(() {
      _trackingDrag = false;
      _dragPosition = null;
    });
  }

  Future<void> _finishDrag() async {
    final position = _dragPosition;
    if (position == null) return;
    final index = position.round();
    final target = _order[index];
    final onTabTap = widget.onTabTap;
    if (onTabTap != null) {
      _cancelDrag();
      if (target != widget.current) onTabTap(target);
      return;
    }
    final sequence = _dragSequence;
    final shell = MainShell.maybeOf(context);
    setState(() {
      _trackingDrag = false;
      _dragPosition = index.toDouble();
    });
    await Future.wait([
      Future<void>.delayed(_snapDuration),
      if (shell != null) shell.endSlide(target),
    ]);
    if (mounted && sequence == _dragSequence) _cancelDrag();
  }

  void _selectTab(MainScreen target) {
    final onTabTap = widget.onTabTap;
    if (onTabTap != null) {
      onTabTap(target);
      return;
    }
    final shell = MainShell.maybeOf(context);
    if (target == widget.current) {
      shell?.fireCurrentPagePrimaryAction();
    } else if (shell?.pagesLocked != true) {
      shell?.gotoPage(target);
    }
  }

  double _pagePosition() {
    final controller = widget.pageController;
    if (controller != null &&
        controller.hasClients &&
        controller.position.hasContentDimensions) {
      final page = controller.page;
      if (page != null) return page.clamp(0.0, _order.length - 1.0);
    }
    return _order.indexOf(widget.current).toDouble();
  }

  IconData _activeActionIcon(MainScreen page, bool isGraph) {
    if (page == MainScreen.records) {
      return isGraph ? Icons.history : Icons.bar_chart;
    }
    return Icons.add;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final showFloatingButton = !widget.transparentBg;
    final topSpace = showFloatingButton ? 16.0 : 0.0;
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: MainTabBar.barHeight + topSpace,
          child: LayoutBuilder(
            builder: (_, constraints) => GestureDetector(
              behavior: HitTestBehavior.deferToChild,
              onHorizontalDragStart: (details) =>
                  _updateDrag(details.localPosition.dx, constraints.maxWidth),
              onHorizontalDragUpdate: (details) =>
                  _updateDrag(details.localPosition.dx, constraints.maxWidth),
              onHorizontalDragEnd: (_) => _finishDrag(),
              onHorizontalDragCancel: _cancelDrag,
              child: AnimatedBuilder(
                animation: widget.pageController ?? kAlwaysDismissedAnimation,
                builder: (_, _) {
                  final position = _dragPosition ?? _pagePosition();
                  final nearest = position.round();
                  final tabWidth = constraints.maxWidth / _order.length;
                  final buttonSize = tabWidth.clamp(0.0, 52.0);
                  final snap = !_trackingDrag && _dragPosition != null
                      ? _snapDuration
                      : Duration.zero;
                  final strengths = [
                    for (var index = 0; index < _order.length; index++)
                      (1 - (position - index).abs()).clamp(0.0, 1.0),
                  ];
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        top: topSpace,
                        child: ColoredBox(
                          color: widget.transparentBg
                              ? Colors.transparent
                              : cs.surface,
                          child: Material(
                            type: MaterialType.transparency,
                            child: Row(
                              children: [
                                for (final (index, page) in _order.indexed)
                                  Expanded(
                                    child: _Tab(
                                      highlighted: index == nearest,
                                      strength: strengths[index],
                                      color: _color(page),
                                      idleIcon: _idleIcon(page),
                                      label: _shortLabel(page),
                                      hasPopUp: showFloatingButton,
                                      onTap: () => _selectTab(page),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (showFloatingButton)
                        for (final (index, page) in _order.indexed)
                          PositionedDirectional(
                            start: index * tabWidth,
                            width: tabWidth,
                            top: 0,
                            child: Center(
                              child: _TabPopUp(
                                strength: strengths[index],
                                duration: snap,
                                isTutorialTarget: page == widget.current,
                                onTap: () => _selectTab(page),
                                child: _ActiveFloatingButton(
                                  page: page,
                                  size: buttonSize,
                                  color: _color(page),
                                  iconBuilder: (isGraph) =>
                                      _activeActionIcon(page, isGraph),
                                ),
                              ),
                            ),
                          ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  final bool highlighted;
  final double strength;
  final Color color;
  final IconData idleIcon;
  final String label;
  final VoidCallback onTap;
  final bool hasPopUp;

  const _Tab({
    required this.highlighted,
    required this.strength,
    required this.color,
    required this.idleIcon,
    required this.label,
    required this.onTap,
    required this.hasPopUp,
  });

  @override
  Widget build(BuildContext context) {
    final iconAlpha = hasPopUp ? 0.40 * (1 - strength) : 0.40 + 0.60 * strength;
    final labelColor = color.withValues(alpha: 0.55 + 0.45 * strength);

    return InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 22,
              child: Icon(
                idleIcon,
                size: 22,
                color: color.withValues(alpha: iconAlpha),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: highlighted ? FontWeight.w800 : FontWeight.w600,
                color: labelColor,
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabPopUp extends StatelessWidget {
  final double strength;
  final Duration duration;
  final bool isTutorialTarget;
  final VoidCallback onTap;
  final Widget child;

  const _TabPopUp({
    required this.strength,
    required this.duration,
    required this.isTutorialTarget,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: child,
    );
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: strength),
      duration: duration,
      curve: Curves.easeOutBack,
      child: isTutorialTarget
          ? TutorialTarget(id: TutorialTargetIds.tabActiveAdd, child: button)
          : button,
      builder: (_, value, button) {
        if (value <= 0) return const SizedBox.shrink();
        final visibleStrength = value.clamp(0.0, 1.0);
        final restingDrop =
            24 * (1 - Curves.easeOutQuad.transform(visibleStrength));
        final bounce = 44 * (value - visibleStrength);
        return IgnorePointer(
          ignoring: visibleStrength < 0.5,
          child: Transform.translate(
            offset: Offset(0, restingDrop - bounce),
            child: Transform.scale(
              scale: 0.55 + 0.45 * visibleStrength,
              child: Opacity(opacity: visibleStrength, child: button),
            ),
          ),
        );
      },
    );
  }
}

class _ActiveFloatingButton extends StatelessWidget {
  final MainScreen page;
  final double size;
  final Color color;
  final IconData Function(bool isGraph) iconBuilder;

  const _ActiveFloatingButton({
    required this.page,
    required this.size,
    required this.color,
    required this.iconBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: scaffoldBg, width: 3),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.45),
            blurRadius: 10,
            spreadRadius: 1,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: page == MainScreen.records
          ? ValueListenableBuilder<bool>(
              valueListenable: RecordsScreen.showingGraph,
              builder: (_, isGraph, _) =>
                  Icon(iconBuilder(isGraph), size: 26, color: Accents.onAccent),
            )
          : Icon(iconBuilder(false), size: 26, color: Accents.onAccent),
    );
  }
}
