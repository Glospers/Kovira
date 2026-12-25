import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../theme/accents.dart';
import 'package:flutter/services.dart';
import '../screens/home_screen.dart';
import '../screens/income_sources_screen.dart';
import '../screens/records_screen.dart';
import '../screens/bills_screen.dart';
import '../screens/category_editor_screen.dart';
import '../screens/budget_screen.dart';
import '../screens/goals_screen.dart';
import '../app.dart';
import '../data/auto_bill_service.dart';
import '../data/database_vault.dart';
import '../data/settings_service.dart';
import '../models/bill_template.dart';
import '../tutorial/tutorial_ids.dart';
import '../tutorial/tutorial_nav_observer.dart';
import '../tutorial/tutorial_service.dart';
import '../tutorial/tutorial_targets.dart';
import '../utils/money_input.dart';
import 'bill_attention.dart';
import 'live_icon.dart';
import 'main_menu_sheet.dart';
import 'main_tab_bar.dart';

abstract class ShellRefreshable {
  void refreshFromShell();
}

abstract class ShellPrimaryAction {
  void firePrimaryAction();
  bool get hasData => false;
}

Widget shellBottomBar(Widget dedicated, {required MainScreen current}) {
  return ValueListenableBuilder<BottomBarMode>(
    valueListenable: bottomBarModeNotifier,
    builder: (context, mode, _) {
      if (mode != BottomBarMode.dedicated) return const SizedBox.shrink();
      final shell = MainShell.maybeOf(context);
      return TutorialTarget(
        id: TutorialTargetIds.dedActionButton,
        child: GestureDetector(
          onHorizontalDragStart: shell?._startBottomBarDrag,
          onHorizontalDragUpdate: shell?._updateBottomBarDrag,
          onHorizontalDragEnd: shell?._endBottomBarDrag,
          onHorizontalDragCancel: shell?._cancelBottomBarDrag,
          child: dedicated,
        ),
      );
    },
  );
}

class _ShellPageBubbles extends StatelessWidget {
  final MainScreen current;
  final PageController pages;
  const _ShellPageBubbles({required this.current, required this.pages});

  static const _order = [
    MainScreen.records,
    MainScreen.budget,
    MainScreen.accounts,
    MainScreen.dashboard,
    MainScreen.bills,
    MainScreen.categories,
    MainScreen.goals,
  ];

  double get _position {
    if (pages.hasClients && pages.position.hasContentDimensions) {
      final page = pages.page;
      if (page != null) return page;
    }
    return _order.indexOf(current).toDouble();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: pages,
    builder: (_, _) {
      final position = _position;
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, page) in _order.indexed)
            _bubble(page, (1 - (position - index).abs()).clamp(0.0, 1.0)),
        ],
      );
    },
  );

  /// [strength] is how much of the page is on screen.
  Widget _bubble(MainScreen page, double strength) {
    final color = MainScreenChrome.of(page).color;
    return Container(
      key: ValueKey(page),
      width: 8 + 6 * strength,
      height: 8,
      margin: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.40 + 0.60 * strength),
        borderRadius: BorderRadius.circular(4),
        boxShadow: strength > 0
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.55 * strength),
                  blurRadius: 8,
                  spreadRadius: 0.5,
                ),
              ]
            : null,
      ),
    );
  }
}

Widget? buildShellBackButton(BuildContext context) {
  final shell = MainShell.maybeOf(context);
  final target = shell?.backTarget;
  if (shell == null || target == null) return null;
  final chrome = MainScreenChrome.of(target);
  return TutorialTarget(
    id: TutorialTargetIds.shellBackArrow,
    child: InkWell(
      onTap: shell.back,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.arrow_back, size: 20, color: chrome.color),
            const SizedBox(width: 4),
            PulsingGlowIcon(
              icon: chrome.icon,
              size: 20,
              color: chrome.color,
              glowColor: chrome.color,
              maxBlur: 14,
              minOpacity: 0.30,
              maxOpacity: 0.75,
              duration: const Duration(milliseconds: 1400),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget buildModalBackButton(BuildContext context) {
  final chrome = MainScreenChrome.of(MainShell.currentScreen);
  return InkWell(
    onTap: () => Navigator.of(context).pop(),
    borderRadius: BorderRadius.circular(20),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.arrow_back, size: 20, color: chrome.color),
          const SizedBox(width: 4),
          PulsingGlowIcon(
            icon: chrome.icon,
            size: 20,
            color: chrome.color,
            glowColor: chrome.color,
            maxBlur: 14,
            minOpacity: 0.30,
            maxOpacity: 0.75,
            duration: const Duration(milliseconds: 1400),
          ),
        ],
      ),
    ),
  );
}

Widget buildModalBackButtonTo(
  BuildContext context,
  IconData icon,
  Color color,
) {
  return InkWell(
    onTap: () => Navigator.of(context).pop(),
    borderRadius: BorderRadius.circular(20),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.arrow_back, size: 20, color: color),
          const SizedBox(width: 4),
          PulsingGlowIcon(
            icon: icon,
            size: 20,
            color: color,
            glowColor: color,
            maxBlur: 14,
            minOpacity: 0.30,
            maxOpacity: 0.75,
            duration: const Duration(milliseconds: 1400),
          ),
        ],
      ),
    ),
  );
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => MainShellState();

  static MainShellState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<MainShellState>();

  static MainScreen currentScreen = MainScreen.dashboard;

  static MainShellState? _activeState;
  static void refreshAllPages() => _activeState?._refreshAll();
}

class MainShellState extends State<MainShell>
    with TickerProviderStateMixin {
  static const int _initialPage = 3;
  late final PageController _pageCtrl = PageController(
    initialPage: _initialPage,
  );
  bool _dashboardSwipeLocked = false;
  late final AppLifecycleListener _lifecycle;
  Drag? _bottomBarDrag;

  late final AnimationController _jumpFade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );

  /// Moves the pages towards the finger while it slides along the tab bar.
  late final Ticker _slide;
  Duration _slideTime = Duration.zero;
  double _slideTo = 0;

  DateTime? _lastBackPress;

  final List<MainScreen> _history = <MainScreen>[];
  MainScreen _current = MainScreen.dashboard;

  final _SwipeTracker _swipes = _SwipeTracker(_initialPage);
  late final ScrollPhysics _pagePhysics = _ShellPageScrollPhysics(_swipes);

  /// Rises with every jump, so a newer one replaces an older one mid-flight.
  int _navigation = 0;
  bool _navigating = false;

  MainScreen? get backTarget => _history.isNotEmpty ? _history.last : null;

  final _recordsKey = GlobalKey<State<RecordsScreen>>();
  final _budgetKey = GlobalKey<State<BudgetScreen>>();
  final _accountsKey = GlobalKey<State<IncomeSourcesScreen>>();
  final _dashboardKey = GlobalKey<State<HomeScreen>>();
  final _billsKey = GlobalKey<State<BillsScreen>>();
  final _categoriesKey = GlobalKey<State<CategoryEditorScreen>>();
  final _goalsKey = GlobalKey<State<GoalsScreen>>();

  static int indexOf(MainScreen s) {
    switch (s) {
      case MainScreen.records:
        return 0;
      case MainScreen.budget:
        return 1;
      case MainScreen.accounts:
        return 2;
      case MainScreen.dashboard:
        return 3;
      case MainScreen.bills:
        return 4;
      case MainScreen.categories:
        return 5;
      case MainScreen.goals:
        return 6;
    }
  }

  Future<void> gotoPage(
    MainScreen s, {
    bool animate = true,
    bool fade = false,
  }) => _navigateTo(s, animate: animate, fade: fade);

  Future<void> _navigateTo(
    MainScreen s, {
    bool animate = true,
    bool fade = false,
    bool goingBack = false,
    Curve curve = Curves.easeInOutCubic,
  }) async {
    _stopSlide();
    if (!_pageCtrl.hasClients) return;
    if (s == _current && !_navigating && _swipes.target == indexOf(s)) return;
    if (_navigating && _swipes.target == indexOf(s)) return;
    final navigation = ++_navigation;
    _navigating = true;
    final i = indexOf(s);
    final distance = ((_pageCtrl.page ?? i.toDouble()) - i).abs();
    _swipes.target = i;
    try {
      if (animate) {
        await _pageCtrl.animateToPage(
          i,
          duration: Duration(
            milliseconds: (210 + 45 * distance).round().clamp(255, 450),
          ),
          curve: curve,
        );
      } else if (fade) {
        await _jumpFade.forward(from: _jumpFade.value).orCancel;
        if (!mounted || navigation != _navigation) return;
        _pageCtrl.jumpToPage(i);
        _jumpFade.reverse();
      } else {
        _pageCtrl.jumpToPage(i);
      }

      if (!mounted || navigation != _navigation || !_pageCtrl.hasClients) {
        return;
      }
      final position = _pageCtrl.page;
      if (position != null && (position - i).abs() < 0.001) {
        _commitPage(s, goingBack: goingBack);
      }
    } on TickerCanceled {
      return;
    } finally {
      if (navigation == _navigation) _navigating = false;
    }
  }

  /// Shows the pages at [position], a page index that can fall between two.
  void slideTo(double position) {
    if (_shellSwipeLocked || !_pageCtrl.hasClients) return;
    _slideTo = position;
    if (_slide.isActive) return;
    // Pages that are only passed on the way must not count as visited.
    _navigation++;
    _navigating = true;
    _slideTime = Duration.zero;
    _swipes.held = true;
    _slide.start();
  }

  void _stopSlide() {
    _slide.stop();
    _swipes.held = false;
  }

  void _onSlideTick(Duration elapsed) {
    if (!_pageCtrl.hasClients) return;
    final ms = (elapsed - _slideTime).inMicroseconds / 1000;
    _slideTime = elapsed;
    final page = _pageCtrl.page ?? _slideTo;
    final gap = _slideTo - page;
    if (gap == 0) return;
    // Closing most of the gap each frame hides the jump when the finger lands
    // far from the open page.
    final next = gap.abs() < 0.002
        ? _slideTo
        : page + gap * (1 - math.exp(-ms / 30));
    final position = _pageCtrl.position;
    position.jumpTo(next * position.viewportDimension);
  }

  /// Settles on [target] after [slideTo].
  Future<void> endSlide(MainScreen target) {
    if (_slide.isActive) {
      _navigating = false;
      _swipes.target = -1;
    }
    return _navigateTo(target, curve: Curves.easeOutCubic);
  }

  void back() {
    final target = backTarget;
    if (target != null) _navigateTo(target, goingBack: true);
  }

  bool _onScroll(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (notification.depth != 0 || metrics is! PageMetrics) return false;
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      // A finger takes over from whatever was moving the pages.
      _stopSlide();
      _navigation++;
      _navigating = false;
      _swipes.beginDrag();
    } else if (notification is ScrollEndNotification && !_navigating) {
      final page = metrics.page;
      // Touching the screen also ends a scroll. Only a page at rest counts.
      if (page != null && (page - page.round()).abs() < 0.01) {
        _swipes.target = page.round();
        _commitPage(_screenAt(page.round()));
      }
    }
    return false;
  }

  void _commitPage(MainScreen next, {bool goingBack = false}) {
    if (next == _current) return;
    if (goingBack && _history.isNotEmpty) {
      _history.removeLast();
    } else {
      _history.add(_current);
    }
    setState(() => _current = next);
    MainShell.currentScreen = next;
    TutorialNavObserver.instance.notifyDismiss();

    _maybeFireTutorialFor(next);

    final s = _stateForPage(next);
    if (s is ShellRefreshable) (s as ShellRefreshable).refreshFromShell();
  }

  static MainScreen _screenAt(int i) {
    switch (i) {
      case 0:
        return MainScreen.records;
      case 1:
        return MainScreen.budget;
      case 2:
        return MainScreen.accounts;
      case 3:
        return MainScreen.dashboard;
      case 4:
        return MainScreen.bills;
      case 5:
        return MainScreen.categories;
      case 6:
        return MainScreen.goals;
    }
    return MainScreen.dashboard;
  }

  void setDashboardSwipeLocked(bool locked) {
    if (_dashboardSwipeLocked == locked) return;
    setState(() => _dashboardSwipeLocked = locked);
  }

  bool _tutorialActive = false;

  bool get _shellSwipeLocked => _dashboardSwipeLocked || pagesLocked;

  bool get pagesLocked => TutorialService.instance.pagesLocked.value;

  void _onPagesLockedChanged() {
    if (mounted) setState(() {});
  }

  void _startBottomBarDrag(DragStartDetails details) {
    if (_shellSwipeLocked || !_pageCtrl.hasClients) return;
    _bottomBarDrag = _pageCtrl.position.drag(
      details,
      () => _bottomBarDrag = null,
    );
  }

  void _updateBottomBarDrag(DragUpdateDetails details) =>
      _bottomBarDrag?.update(details);

  void _endBottomBarDrag(DragEndDetails details) => _bottomBarDrag?.end(details);

  void _cancelBottomBarDrag() => _bottomBarDrag?.cancel();

  @override
  void initState() {
    super.initState();
    MainShell._activeState = this;
    _slide = createTicker(_onSlideTick);
    TutorialService.instance.isActive.addListener(_onTutorialActiveChanged);
    TutorialService.instance.pagesLocked.addListener(_onPagesLockedChanged);
    _lifecycle = AppLifecycleListener(
      onResume: AutoBillService.instance.run,
      onRestart: _remindUnpaidBills,
    );
    AutoBillService.instance.onPaid = _onBillsPaid;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _maybeFireTutorialFor(_current);
      _checkBills();
    });
  }

  Future<void> _checkBills() async {
    AutoBillService.instance.start();
    if (await DatabaseVault.takeLostKeyNotice() && mounted) {
      await _showLostKeyNotice();
    }
    await _remindUnpaidBills();
  }

  /// Brings unpaid bills up each time the app is opened, unless a form or
  /// dialog is already on top.
  Future<void> _remindUnpaidBills() async {
    await AutoBillService.instance.run();
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (AutoBillService.instance.needsAttention.value.isNotEmpty) {
      await showBillsNeedingAttention(context);
    }
  }

  void _onBillsPaid(List<BillTemplate> paid) {
    if (!mounted) return;
    _refreshAll();
    final first = paid.first;
    final message = paid.length == 1
        ? '${first.icon} ${first.name} paid automatically: '
              '${formatMoney(first.amount)}'
        : '${paid.length} bills paid automatically';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showLostKeyNotice() => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Your records could not be opened'),
      content: const Text(
        'The records on this phone were locked with a key that is no longer '
        'here. This can happen when app data is copied from another phone.\n\n'
        'To get them back, open Settings, then Backup & Restore, and restore '
        'your latest backup.',
      ),
      actions: [
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  void _refreshAll() {
    final keys = [
      _recordsKey,
      _budgetKey,
      _accountsKey,
      _dashboardKey,
      _billsKey,
      _categoriesKey,
      _goalsKey,
    ];
    for (final k in keys) {
      final s = k.currentState;
      if (s is ShellRefreshable) (s as ShellRefreshable).refreshFromShell();
    }
  }

  MainScreen get currentPage => _current;

  State? _stateForPage(MainScreen p) {
    switch (p) {
      case MainScreen.records:
        return _recordsKey.currentState;
      case MainScreen.budget:
        return _budgetKey.currentState;
      case MainScreen.accounts:
        return _accountsKey.currentState;
      case MainScreen.dashboard:
        return _dashboardKey.currentState;
      case MainScreen.bills:
        return _billsKey.currentState;
      case MainScreen.categories:
        return _categoriesKey.currentState;
      case MainScreen.goals:
        return _goalsKey.currentState;
    }
  }

  void fireCurrentPagePrimaryAction() {
    final s = _stateForPage(_current);
    if (s is ShellPrimaryAction) {
      (s as ShellPrimaryAction).firePrimaryAction();
    }
  }

  bool pageHasData(MainScreen p) {
    final s = _stateForPage(p);
    if (s is ShellPrimaryAction) {
      return (s as ShellPrimaryAction).hasData;
    }
    return false;
  }

  void _onTutorialActiveChanged() {
    if (!mounted) return;
    final v = TutorialService.instance.isActive.value;
    if (v != _tutorialActive) setState(() => _tutorialActive = v);
  }

  @override
  void dispose() {
    if (MainShell._activeState == this) MainShell._activeState = null;
    TutorialService.instance.isActive.removeListener(_onTutorialActiveChanged);
    TutorialService.instance.pagesLocked.removeListener(_onPagesLockedChanged);
    _lifecycle.dispose();
    AutoBillService.instance.stop();
    _cancelBottomBarDrag();
    _pageCtrl.dispose();
    _jumpFade.dispose();
    _slide.dispose();
    super.dispose();
  }

  void _maybeFireTutorialFor(MainScreen s) {
    switch (s) {
      case MainScreen.dashboard:
        TutorialService.instance.showChain(context, const [
          TutorialIds.dashWelcomeTopcard,
          TutorialIds.dashExpenseBtn,
          TutorialIds.dashSettingsGear,
          TutorialIds.dashNavigation,
        ]);
        break;
      case MainScreen.accounts:
        TutorialService.instance.show(context, TutorialIds.accountsAddBtn);
        break;
      case MainScreen.bills:
        TutorialService.instance.show(context, TutorialIds.billsAddBtn);
        break;
      case MainScreen.categories:
        TutorialService.instance.show(context, TutorialIds.categoriesAddBtn);
        break;
      case MainScreen.goals:
        TutorialService.instance.show(context, TutorialIds.goalsAddBtn);
        break;
      case MainScreen.budget:
        TutorialService.instance.show(context, TutorialIds.budgetAddBtn);
        break;
      case MainScreen.records:
        TutorialService.instance.showChain(context, const [
          TutorialIds.recordsIntro,
          TutorialIds.recordsGraphMode,
        ]);
        break;
    }
  }

  void _handleSystemPop() {
    if (_tutorialActive) return;
    if (_history.isNotEmpty) {
      back();
      return;
    }
    if (_current != MainScreen.dashboard) {
      _navigateTo(MainScreen.dashboard, animate: false, fade: true);
      return;
    }
    final now = DateTime.now();
    if (_lastBackPress == null ||
        now.difference(_lastBackPress!) > const Duration(seconds: 2)) {
      _lastBackPress = now;
      if (mounted) {
        final cs = Theme.of(context).colorScheme;
        final orange = Accents.orange;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            padding: EdgeInsets.zero,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
            content: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: orange, width: 1.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.exit_to_app, size: 16, color: orange),
                    const SizedBox(width: 8),
                    Text(
                      'Press back again to exit',
                      style: TextStyle(
                        color: orange,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      return;
    }
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final body = Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: PageView(
            controller: _pageCtrl,
            // The built-in snapping would override _pagePhysics, which snaps too.
            pageSnapping: false,
            physics: _shellSwipeLocked && _bottomBarDrag == null
                ? const NeverScrollableScrollPhysics()
                : _pagePhysics,
            children: [
              RecordsScreen(key: _recordsKey),
              BudgetScreen(key: _budgetKey),
              IncomeSourcesScreen(key: _accountsKey),
              HomeScreen(key: _dashboardKey),
              BillsScreen(key: _billsKey),
              CategoryEditorScreen(key: _categoriesKey),
              GoalsScreen(key: _goalsKey),
            ],
          ),
        ),
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _jumpFade,
            builder: (_, _) => Opacity(
              opacity: _jumpFade.value,
              child: Container(
                color: Theme.of(context).scaffoldBackgroundColor,
              ),
            ),
          ),
        ),
      ],
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleSystemPop();
      },
      child: ValueListenableBuilder<BottomBarMode>(
        valueListenable: bottomBarModeNotifier,
        builder: (_, mode, _) {
          final safeBottom = MediaQuery.paddingOf(context).bottom;
          final showTabs = mode == BottomBarMode.tabs;
          final scaffold = Scaffold(
            backgroundColor: Colors.transparent,
            resizeToAvoidBottomInset: false,
            body: body,
            bottomNavigationBar: showTabs
                ? ColoredBox(
                    color: Theme.of(context).colorScheme.surface,
                    child: SizedBox(height: MainTabBar.barHeight + safeBottom),
                  )
                : null,
          );
          return Stack(
            children: [
              scaffold,
              if (showTabs)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: MainTabBar(current: _current, pageController: _pageCtrl),
                )
              else
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: safeBottom + 88,
                  child: IgnorePointer(
                    child: _ShellPageBubbles(
                      current: _current,
                      pages: _pageCtrl,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Remembers which page the shell is heading for.
class _SwipeTracker {
  _SwipeTracker(this.target) : _origin = target;

  int target;
  int _origin;

  /// True while a finger on the tab bar holds the pages in place.
  bool held = false;

  void beginDrag() => _origin = target;
}

/// Counts each swipe from the page the last one was heading for, so quick
/// swipes add up instead of being absorbed by the running animation.
class _ShellPageScrollPhysics extends PageScrollPhysics {
  final _SwipeTracker swipes;

  const _ShellPageScrollPhysics(this.swipes, {super.parent});

  @override
  _ShellPageScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _ShellPageScrollPhysics(swipes, parent: buildParent(ancestor));
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (swipes.held) return null;
    if (position is! PageMetrics || position.viewportDimension <= 0) {
      return super.createBallisticSimulation(position, velocity);
    }
    final tolerance = toleranceFor(position);
    final extent = position.viewportDimension;
    final page = position.pixels / extent;
    final last = (position.maxScrollExtent / extent).round();
    final int target;
    if (velocity > tolerance.velocity) {
      target = math.max(swipes._origin + 1, page.floor());
    } else if (velocity < -tolerance.velocity) {
      target = math.min(swipes._origin - 1, page.ceil());
    } else {
      target = page.round();
    }
    swipes.target = target.clamp(0, last);
    final pixels = swipes.target * extent;
    if ((pixels - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      pixels,
      velocity,
      tolerance: tolerance,
    );
  }

  @override
  double get dragStartDistanceMotionThreshold => 18.0;

  @override
  double get minFlingDistance => 18.0;

  @override
  double get minFlingVelocity => 300.0;
}
