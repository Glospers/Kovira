import 'package:flutter/material.dart';
import '../theme/accents.dart';
import '../widgets/bill_attention.dart';
import '../widgets/app_bar_icon_button.dart';
import 'package:flutter/gestures.dart';
import 'package:intl/intl.dart';
import '../data/database_helper.dart';
import '../models/category.dart';
import '../models/due_group.dart';
import '../models/income_source.dart';
import '../models/ledger_entry.dart';
import '../models/goal.dart';
import '../utils/currency_symbol.dart';
import '../utils/money_input.dart';
import '../widgets/category_icon.dart';
import '../theme/app_colors.dart';
import 'add_entry_screen.dart';
import 'category_detail_screen.dart';
import 'due_history_screen.dart';
import 'settings_screen.dart';
import '../widgets/live_icon.dart';
import '../widgets/auto_scroll.dart';
import '../widgets/main_menu_sheet.dart';
import '../widgets/main_shell.dart';
import '../tutorial/learn_button.dart';
import '../tutorial/tutorial_ids.dart';
import '../tutorial/tutorial_nav_observer.dart';
import '../tutorial/tutorial_service.dart';
import '../tutorial/tutorial_targets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    implements ShellRefreshable, ShellPrimaryAction {
  @override
  void refreshFromShell() => _load();

  @override
  void firePrimaryAction() => _addExpense();

  @override
  bool get hasData => entries.isNotEmpty;

  Future<void> _addExpense() async {
    if (!await _requireSource('add an expense')) return;
    if (!mounted) return;
    final c = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddEntryScreen()),
    );
    if (c == true && mounted) _load();
  }

  List<IncomeSource> sources = [];
  List<Category> categories = [];
  List<LedgerEntry> entries = [];
  int totalMoney = 0, spentThisMonth = 0, incomeThisMonth = 0;
  List<DueMonthSummary> _dueSummaries = [];
  int _duesRecordedThisMonth = 0;
  int _duesPaidThisMonth = 0;
  int _duesCarriedOver = 0;
  int totalDue = 0;

  List<Goal> goals = [];
  int budgetTotal = 0;
  int budgetSpent = 0;
  Map<int, int> _budgetLimits = {};
  Map<int, int> _spentByCategory = {};
  bool _accountsExpanded = false;
  bool _goalsExpanded = false;
  bool _budgetExpanded = false;

  bool _accountsCardDragging = false;
  double _accountsCardDragDy = 0;
  bool _goalsCardDragging = false;
  double _goalsCardDragDy = 0;
  bool _budgetCardDragging = false;
  double _budgetCardDragDy = 0;
  final ScrollController _activityScrollCtrl = ScrollController();

  int _topPageIndex = 1;

  double _topCardDx = 0;

  int _lastCardDir = 1;

  int? _tutPrevSpent;
  int? _tutPrevDue;
  int? _tutPrevActivity;

  int _nextTopPage(int from, int dir) {
    const count = 3;
    return (from + dir + count) % count;
  }

  Color _topCardTintForIndex(ColorScheme cs, int index) {
    switch (index) {
      case 0:
        return PageColors.goals;
      case 1:
        return PageColors.accounts;
      default:
        return Accents.deepOrange;
    }
  }

  Widget _swipeArrowOverlay(double dx, double threshold, Color color) {
    final intensity = (dx.abs() / threshold).clamp(0.0, 1.0);
    if (intensity <= 0) return const SizedBox.shrink();
    final goingLeft = dx > 0;
    return Positioned(
      left: goingLeft ? 12 : null,
      right: goingLeft ? null : 12,
      top: 0,
      bottom: 0,
      child: IgnorePointer(
        child: Center(
          child: Opacity(
            opacity: intensity,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.55 * intensity),
                    blurRadius: 18 * intensity,
                    spreadRadius: 1 + 2 * intensity,
                  ),
                ],
              ),
              child: Icon(
                goingLeft ? Icons.arrow_forward_ios : Icons.arrow_back_ios_new,
                color: color,
                size: 28,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await DatabaseHelper.instance.snapshotMonthlyStart();
    final db = DatabaseHelper.instance;
    sources = await db.getActiveSources();
    categories = await db.getCategories();
    entries = await db.getEntriesForMonth(DateTime.now());
    totalMoney = await db.totalBalance();
    spentThisMonth = await db.spentThisMonth();
    incomeThisMonth = await db.incomeThisMonth();
    final dues = await db.getDueMonthSummaries(DateTime.now());
    _dueSummaries = dues
        .where((summary) => summary.group.remainingDue > 0)
        .toList();
    _duesRecordedThisMonth = dues.fold(0, (total, due) => total + due.recorded);
    _duesPaidThisMonth = dues.fold(0, (total, due) => total + due.paid);
    _duesCarriedOver = _dueSummaries.fold(0, (total, due) => total + due.carriedOver);
    totalDue = _dueSummaries.fold(0, (total, due) => total + due.group.remainingDue);
    goals = await db.getGoals();
    _budgetLimits = await db.getAllBudgets();
    final spentByCategory = <int, int>{};
    for (final e in entries) {
      final cleared = e.clearedExpenseAmount;
      if (cleared <= 0) continue;
      spentByCategory[e.categoryId] =
          (spentByCategory[e.categoryId] ?? 0) + cleared;
    }
    _spentByCategory = spentByCategory;
    budgetTotal = _budgetLimits.values.fold<int>(0, (s, v) => s + v);
    budgetSpent = _budgetLimits.entries.fold<int>(0, (s, e) {
      return s + (spentByCategory[e.key] ?? 0);
    });
    if (!mounted) return;
    setState(() {});
    _checkTutorialTransitions();
  }

  void _checkTutorialTransitions() {
    final activityCount = entries
        .where((e) => e.type == 'income' || e.type == 'transfer')
        .length;
    final prevSpent = _tutPrevSpent;
    final prevDue = _tutPrevDue;
    final prevAct = _tutPrevActivity;
    _tutPrevSpent = spentThisMonth;
    _tutPrevDue = totalDue;
    _tutPrevActivity = activityCount;
    if (prevSpent == null || prevDue == null || prevAct == null) return;
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (prevAct == 0 && activityCount > 0) {
        TutorialService.instance.show(context, TutorialIds.dashActivityStrip);
      }
      if (prevSpent == 0 && spentThisMonth > 0) {
        TutorialService.instance.show(context, TutorialIds.dashExpenseSection);
      }
      if (prevDue == 0 && totalDue > 0) {
        TutorialService.instance.show(context, TutorialIds.dashDueSection);
      }
    });
  }

  @override
  void dispose() {
    _activityScrollCtrl.dispose();
    super.dispose();
  }

  Future<bool> _requireSource(String action) async {
    if (sources.isNotEmpty) return true;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text(
          'No income sources yet',
          style: TextStyle(fontSize: 20),
        ),
        content: Text(
          'You need to add at least one income source before you can $action.',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              MainShell.maybeOf(context)?.gotoPage(MainScreen.accounts);
            },
            child: const Text('Add Income Source'),
          ),
        ],
      ),
    );
    return false;
  }

  void _openMenu() {
    showMainMenuSheet(
      context,
      current: MainScreen.dashboard,
      requireSource: _requireSource,
    );
  }

  Color _goalProgressColor(double ratio) => ProgressColors.goalProgress(ratio);

  Color _budgetProgressColor(double ratio, {required bool overBudget}) =>
      ProgressColors.budgetProgress(ratio, overBudget: overBudget);

  bool get _goalsChevronVisible =>
      goals.length > 2 && !_goalsExpanded && !_goalsCardDragging;

  bool get _budgetChevronVisible =>
      _budgetedCategories().length > 2 &&
      !_budgetExpanded &&
      !_budgetCardDragging;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        leadingWidth: 80,
        leading: buildShellBackButton(context),
        automaticallyImplyLeading: false,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PulsingGlowIcon(
              icon: Icons.shopping_bag_outlined,
              size: 22,
              color: PageColors.dashboard,
              glowColor: PageColors.dashboard,
              maxBlur: 16,
              minOpacity: 0.35,
              maxOpacity: 0.85,
              duration: Duration(milliseconds: 1400),
            ),
            SizedBox(width: 8),
            Text(
              'Expenses',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          const LearnButton(page: MainScreen.dashboard),
          TutorialTarget(
            id: TutorialTargetIds.dashSettingsGear,
            child: AppBarIconButton.settings(
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
                if (!mounted) return;
                _load();
              },
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          const BillAttentionCard(margin: EdgeInsets.only(bottom: 14)),
          TutorialTarget(
            id: TutorialTargetIds.dashTopCard,
            child: _topSection(),
          ),
          const SizedBox(height: 16),
          if (_dueSummaries.isNotEmpty || _duesRecordedThisMonth > 0 || _duesPaidThisMonth > 0) ...[
            TutorialTarget(
              id: TutorialTargetIds.dashDueSection,
              child: _dueSection(),
            ),
            const SizedBox(height: 16),
          ],
          TutorialTarget(
            id: TutorialTargetIds.dashExpenseSection,
            child: _expenseSection(),
          ),
          const SizedBox(height: 8),
        ],
      ),
      bottomNavigationBar: shellBottomBar(
        TutorialTarget(
          id: TutorialTargetIds.dashExpenseBtn,
          child: _bottomBar(),
        ),
        current: MainScreen.dashboard,
      ),
    );
  }

  Widget _topSection() {
    final cs = Theme.of(context).colorScheme;
    final acctActivity = entries
        .where((e) => e.type == 'income' || e.type == 'transfer')
        .toList();

    final pageTints = <Color>[
      PageColors.goals,
      PageColors.accounts,
      PageColors.budget,
    ];
    final tint = pageTints[_topPageIndex];
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final base = isDark
        ? Color.lerp(cs.surface, tint, 0.18)!
        : Color.lerp(tint, Colors.white, 0.30)!;
    final accent = isDark
        ? Color.lerp(cs.surface, tint, 0.32)!
        : Color.lerp(tint, Colors.white, 0.20)!;
    final onCard = isDark ? cs.onSurface : Accents.onAccent;
    final showAccountsActivity = _topPageIndex == 1 && acctActivity.isNotEmpty;

    final indicatorTopPad = _topPageIndex == 1 ? 1.0 : 6.0;

    final indicatorBottomPad = _topPageIndex == 1
        ? (_accountsExpanded && showAccountsActivity ? 6.0 : 1.0)
        : 10.0;

    final bodyHeight = _topCardBodyHeight();

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) {
          MainShell.maybeOf(context)?.setDashboardSwipeLocked(true);
          setState(() => _topCardDx = 0);
        },
        onHorizontalDragUpdate: (d) {
          setState(() => _topCardDx += d.delta.dx);
        },
        onHorizontalDragEnd: (d) {
          final dx = _topCardDx;
          final v = d.primaryVelocity ?? 0;
          setState(() => _topCardDx = 0);
          MainShell.maybeOf(context)?.setDashboardSwipeLocked(false);
          if (dx.abs() < 40 && v.abs() < 250) return;
          final dir = (v != 0 ? v > 0 : dx > 0) ? -1 : 1;
          final next = _nextTopPage(_topPageIndex, dir);
          setState(() {
            _lastCardDir = dir;
            _topPageIndex = next;
          });
          TutorialNavObserver.instance.notifyDismiss();
        },
        onHorizontalDragCancel: () {
          if (_topCardDx != 0) {
            setState(() => _topCardDx = 0);
          }
          MainShell.maybeOf(context)?.setDashboardSwipeLocked(false);
        },
        onVerticalDragStart: (_) {
          setState(() {
            if (_topPageIndex == 0) {
              _goalsCardDragging = true;
              _goalsCardDragDy = 0;
            } else if (_topPageIndex == 1) {
              _accountsCardDragging = true;
              _accountsCardDragDy = 0;
            } else {
              _budgetCardDragging = true;
              _budgetCardDragDy = 0;
            }
          });
        },
        onVerticalDragUpdate: (d) {
          setState(() {
            if (_topPageIndex == 0) {
              _goalsCardDragDy += d.delta.dy;
            } else if (_topPageIndex == 1) {
              _accountsCardDragDy += d.delta.dy;
            } else {
              _budgetCardDragDy += d.delta.dy;
            }
          });
        },
        onVerticalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          setState(() {
            final downward =
                v > 250 ||
                (v == 0 &&
                    ((_topPageIndex == 0 && _goalsCardDragDy > 30) ||
                        (_topPageIndex == 1 && _accountsCardDragDy > 30) ||
                        (_topPageIndex == 2 && _budgetCardDragDy > 30)));
            final upward =
                v < -250 ||
                (v == 0 &&
                    ((_topPageIndex == 0 && _goalsCardDragDy < -30) ||
                        (_topPageIndex == 1 && _accountsCardDragDy < -30) ||
                        (_topPageIndex == 2 && _budgetCardDragDy < -30)));

            if (_topPageIndex == 0) {
              if (downward && _hasMoreGoals()) _goalsExpanded = true;
              if (upward) _goalsExpanded = false;
              _goalsCardDragging = false;
              _goalsCardDragDy = 0;
            } else if (_topPageIndex == 1) {
              if (downward && _hasMoreAccounts()) _accountsExpanded = true;
              if (upward) _accountsExpanded = false;
              _accountsCardDragging = false;
              _accountsCardDragDy = 0;
            } else {
              if (downward && _hasMoreBudgetRows()) _budgetExpanded = true;
              if (upward) _budgetExpanded = false;
              _budgetCardDragging = false;
              _budgetCardDragDy = 0;
            }
          });
        },
        onVerticalDragCancel: () {
          setState(() {
            _goalsCardDragging = false;
            _goalsCardDragDy = 0;
            _accountsCardDragging = false;
            _accountsCardDragDy = 0;
            _budgetCardDragging = false;
            _budgetCardDragDy = 0;
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [accent, base],
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                height: bodyHeight,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) {
                    MainShell.maybeOf(context)?.setDashboardSwipeLocked(true);
                  },
                  onPointerUp: (_) {
                    MainShell.maybeOf(context)?.setDashboardSwipeLocked(false);
                  },
                  onPointerCancel: (_) {
                    MainShell.maybeOf(context)?.setDashboardSwipeLocked(false);
                  },
                  child: RawGestureDetector(
                    behavior: HitTestBehavior.translucent,
                    gestures: {
                      HorizontalDragGestureRecognizer:
                          GestureRecognizerFactoryWithHandlers<
                            HorizontalDragGestureRecognizer
                          >(() => HorizontalDragGestureRecognizer(), (
                            instance,
                          ) {
                            instance.dragStartBehavior = DragStartBehavior.down;
                            instance.onStart = (_) {
                              setState(() => _topCardDx = 0);
                            };
                            instance.onUpdate = (d) {
                              setState(() => _topCardDx += d.delta.dx);
                            };
                            instance.onEnd = (d) {
                              final dx = _topCardDx;
                              final v = d.primaryVelocity ?? 0;
                              setState(() => _topCardDx = 0);
                              MainShell.maybeOf(
                                context,
                              )?.setDashboardSwipeLocked(false);
                              if (dx.abs() < 40 && v.abs() < 250) return;
                              final dir = (v != 0 ? v > 0 : dx > 0) ? -1 : 1;
                              final next = _nextTopPage(_topPageIndex, dir);
                              setState(() {
                                _lastCardDir = dir;
                                _topPageIndex = next;
                              });
                              TutorialNavObserver.instance.notifyDismiss();
                            };
                            instance.onCancel = () {
                              if (_topCardDx != 0) {
                                setState(() => _topCardDx = 0);
                              }
                              MainShell.maybeOf(
                                context,
                              )?.setDashboardSwipeLocked(false);
                            };
                          }),
                    },
                    child: Stack(
                      children: [
                        ClipRect(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 280),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, anim) {
                              final incoming =
                                  (child.key == ValueKey(_topPageIndex));
                              final from = incoming
                                  ? (_lastCardDir > 0 ? 1.0 : -1.0)
                                  : (_lastCardDir > 0 ? -1.0 : 1.0);
                              return SlideTransition(
                                position: anim.drive(
                                  Tween<Offset>(
                                    begin: Offset(from, 0),
                                    end: Offset.zero,
                                  ),
                                ),
                                child: FadeTransition(
                                  opacity: anim,
                                  child: child,
                                ),
                              );
                            },
                            child: KeyedSubtree(
                              key: ValueKey(_topPageIndex),
                              child: _topPageIndex == 0
                                  ? _goalsCarouselPage(onCard, tint)
                                  : _topPageIndex == 1
                                  ? _accountsCarouselPage(cs, onCard)
                                  : _budgetCarouselPage(onCard, tint),
                            ),
                          ),
                        ),
                        _swipeArrowOverlay(
                          _topCardDx,
                          80,
                          _topCardTintForIndex(
                            cs,
                            _nextTopPage(
                              _topPageIndex,
                              _topCardDx > 0 ? -1 : 1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              Padding(
                padding: EdgeInsets.only(
                  top: indicatorTopPad,
                  bottom: indicatorBottomPad,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ...List.generate(3, (i) {
                      final on = i == _topPageIndex;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        width: on ? 12 : 4,
                        height: 4,
                        decoration: BoxDecoration(
                          color: on ? tint : onCard.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      );
                    }),
                    if (_topPageIndex == 0 && _goalsChevronVisible) ...[
                      const SizedBox(width: 4),
                      _footerChevron(
                        color: tint,
                        background: tint.withValues(alpha: 0.16),
                        onTap: () => setState(() => _goalsExpanded = true),
                      ),
                    ] else if (_topPageIndex == 1 && _chevronVisible) ...[
                      const SizedBox(width: 4),
                      _footerChevron(
                        color: tint,
                        background: tint.withValues(alpha: 0.16),
                        onTap: () => setState(() => _accountsExpanded = true),
                      ),
                    ] else if (_topPageIndex == 2 && _budgetChevronVisible) ...[
                      const SizedBox(width: 4),
                      _footerChevron(
                        color: tint,
                        background: tint.withValues(alpha: 0.16),
                        onTap: () => setState(() => _budgetExpanded = true),
                      ),
                    ],
                  ],
                ),
              ),
              if (_topPageIndex == 1) ...[
                if (showAccountsActivity)
                  Container(
                    height: 1,
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                    color: onCard.withValues(alpha: 0.18),
                  ),
                SizedBox(
                  height: 34,
                  child: showAccountsActivity
                      ? _accountActivityLine(cs, acctActivity)
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _accountsCarouselPage(ColorScheme cs, Color onCard) {
    void goToAccounts() {
      MainShell.maybeOf(context)?.gotoPage(MainScreen.accounts);
    }

    return GestureDetector(
      onTap: goToAccounts,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: _accountsColumn(cs, onCard),
      ),
    );
  }

  bool _hasMoreAccounts() => sources.length > 3;

  bool _hasMoreGoals() => goals.length > 2;

  bool _hasMoreBudgetRows() => _budgetedCategories().length > 2;

  double _topCardBodyHeight() {
    const goalsBudgetBase = 136.0;
    const accountsBase = 136.0;
    const rowHeight = 28.0;
    final textScale = (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(
      1.0,
      1.6,
    );
    final scaleExtra = (textScale - 1.0) * 64.0;
    int extraRows = 0;
    if (_topPageIndex == 0 && _goalsExpanded) {
      extraRows = goals.length > 2 ? goals.length - 2 : 0;
    } else if (_topPageIndex == 1 && _accountsExpanded) {
      extraRows = sources.length > 3 ? sources.length - 3 : 0;
    } else if (_topPageIndex == 2 && _budgetExpanded) {
      final budgetRows = _budgetedCategories().length;
      extraRows = budgetRows > 2 ? budgetRows - 2 : 0;
    }
    final pageBase = _topPageIndex == 1 ? accountsBase : goalsBudgetBase;
    return pageBase + scaleExtra + (rowHeight * extraRows);
  }

  bool get _chevronVisible =>
      _hasMoreAccounts() && !_accountsExpanded && !_accountsCardDragging;

  Widget _goalsCarouselPage(Color onCard, Color tint) {
    final totalSaved = goals.fold<int>(0, (s, g) => s + g.savedAmount);
    final totalTarget = goals.fold<int>(0, (s, g) => s + g.targetAmount);
    final totalLeft = totalTarget - totalSaved;
    final hasGoals = goals.isNotEmpty;
    final shownGoals = _goalsExpanded ? goals : goals.take(2).toList();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => MainShell.maybeOf(context)?.gotoPage(MainScreen.goals),

      child: ClipRect(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.flag_outlined,
                    size: hasGoals ? 20 : 18,
                    color: tint,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      hasGoals
                          ? 'Goals · ${formatMoney(totalSaved)} saved'
                          : 'Goals',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: hasGoals ? 15 : 13,
                        fontWeight: FontWeight.w700,
                        color: onCard.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                  if (hasGoals) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (totalLeft < 0 ? Accents.red.shade400 : tint)
                            .withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        totalLeft < 0
                            ? 'over ${formatMoney(-totalLeft)}'
                            : '${formatMoney(totalLeft)} left',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: onCard,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              if (!hasGoals) ...[
                const Spacer(),
                Text(
                  'No goals yet',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: onCard,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Tap to set a savings target',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: tint,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.arrow_forward, size: 14, color: tint),
                  ],
                ),
                const Spacer(),
              ] else
                Expanded(
                  child: Align(
                    alignment: shownGoals.length <= 1
                        ? Alignment.center
                        : Alignment.topCenter,
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 4),
                      physics: _goalsExpanded
                          ? const ClampingScrollPhysics()
                          : const NeverScrollableScrollPhysics(),
                      itemCount: shownGoals.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 5),
                      itemBuilder: (_, i) =>
                          _goalSummaryRow(shownGoals[i], onCard),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _budgetCarouselPage(Color onCard, Color tint) {
    final hasBudget = budgetTotal > 0;
    final remaining = budgetTotal - budgetSpent;
    final over = budgetSpent > budgetTotal;
    final budgeted = _budgetedCategories();
    final shownBudgeted = _budgetExpanded
        ? budgeted
        : budgeted.take(2).toList();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => MainShell.maybeOf(context)?.gotoPage(MainScreen.budget),

      child: ClipRect(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.pie_chart_outline,
                    size: hasBudget ? 20 : 18,
                    color: tint,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      hasBudget
                          ? 'Budget · ${formatMoney(budgetSpent)} spent'
                          : 'Budget',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: hasBudget ? 15 : 13,
                        fontWeight: FontWeight.w700,
                        color: onCard.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                  if (hasBudget) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (over ? Accents.red.shade400 : tint).withValues(
                          alpha: 0.22,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        over
                            ? 'over ${formatMoney(-remaining)}'
                            : '${formatMoney(remaining)} left',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: onCard,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              if (!hasBudget) ...[
                const Spacer(),
                Text(
                  'No monthly budget set',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: onCard,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Tap to cap spending per tag',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: tint,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.arrow_forward, size: 14, color: tint),
                  ],
                ),
                const Spacer(),
              ] else
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.only(bottom: 4),
                    physics: _budgetExpanded
                        ? const ClampingScrollPhysics()
                        : const NeverScrollableScrollPhysics(),
                    itemCount: shownBudgeted.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 5),
                    itemBuilder: (_, i) {
                      final c = shownBudgeted[i];
                      final limit = _budgetLimits[c.id] ?? 0;
                      final spent = _spentByCategory[c.id] ?? 0;
                      return _budgetSummaryRow(c, spent, limit, onCard);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Category> _budgetedCategories() {
    final list = categories
        .where((c) => (_budgetLimits[c.id] ?? 0) > 0)
        .toList();
    list.sort((a, b) {
      final bLimit = _budgetLimits[b.id] ?? 0;
      final aLimit = _budgetLimits[a.id] ?? 0;
      final bSpent = _spentByCategory[b.id] ?? 0;
      final aSpent = _spentByCategory[a.id] ?? 0;
      final bRatio = bLimit == 0 ? 0.0 : bSpent / bLimit;
      final aRatio = aLimit == 0 ? 0.0 : aSpent / aLimit;
      return bRatio.compareTo(aRatio);
    });
    return list;
  }

  Widget _footerChevron({
    required Color color,
    required Color background,
    required VoidCallback onTap,
  }) {
    return Material(
      color: background,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: Icon(Icons.keyboard_arrow_down, size: 16, color: color),
        ),
      ),
    );
  }

  Widget _goalSummaryRow(Goal goal, Color onCard) {
    final ratio = goal.progress;
    final fill = _goalProgressColor(ratio);
    final left = goal.targetAmount - goal.savedAmount;
    final info =
        'saved ${formatMoney(goal.savedAmount)} | Left ${formatMoney(left > 0 ? left : 0)}';

    return Row(
      children: [
        Text(goal.icon, style: const TextStyle(fontSize: 22)),
        const SizedBox(width: 6),
        Expanded(
          flex: 2,
          child: Text(
            goal.name,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: onCard.withValues(alpha: 0.9),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          flex: 8,
          child: _rowProgressBar(
            text: info,
            ratio: ratio,
            fill: fill,
            onCard: onCard,
          ),
        ),
      ],
    );
  }

  Widget _budgetSummaryRow(Category c, int spent, int limit, Color onCard) {
    final ratio = limit == 0 ? 0.0 : (spent / limit).clamp(0.0, 1.0);
    final over = spent > limit;
    final fill = _budgetProgressColor(ratio, overBudget: over);
    final left = limit - spent;
    final info =
        'spent ${formatMoney(spent)} | Left ${formatMoney(left > 0 ? left : 0)}';
    return Row(
      children: [
        RawCategoryIcon(icon: c.icon, color: c.color, size: 22),
        const SizedBox(width: 6),
        Expanded(
          flex: 2,
          child: Text(
            c.name,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: onCard.withValues(alpha: 0.9),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          flex: 8,
          child: _rowProgressBar(
            text: info,
            ratio: ratio,
            fill: fill,
            onCard: onCard,
          ),
        ),
      ],
    );
  }

  Widget _rowProgressBar({
    required String text,
    required double ratio,
    required Color fill,
    required Color onCard,
  }) {
    final clamped = ratio.clamp(0.0, 1.0);
    const textStyle = TextStyle(
      fontSize: 10.75,
      fontWeight: FontWeight.w900,
      letterSpacing: 0.1,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 19,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: Container(
                color: Theme.of(context).brightness == Brightness.dark
                    ? onCard.withValues(alpha: 0.14)
                    : Colors.black.withValues(alpha: 0.06),
              ),
            ),
            Positioned.fill(
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: clamped,
                child: Container(color: fill),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: textStyle.copyWith(color: Colors.black87),
              ),
            ),
            Positioned.fill(
              child: ClipRect(
                clipper: _LeftRatioClipper(clamped),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Center(
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: textStyle.copyWith(color: Accents.onAccent),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _accountsColumn(ColorScheme cs, Color onCard) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final tint = PageColors.accounts;
    final fg = isDark ? Color.lerp(tint, Colors.white, 0.6)! : onCard;
    if (sources.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.account_balance_wallet_outlined,
                size: 18,
                color: tint,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Income Sources',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: onCard.withValues(alpha: 0.85),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Spacer(),
          Text(
            'No income sources yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: onCard,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Tap to add an income source',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: tint,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.arrow_forward, size: 14, color: tint),
            ],
          ),
          const Spacer(),
        ],
      );
    }

    final useCount = <int, int>{};
    for (final e in entries) {
      useCount[e.sourceId] = (useCount[e.sourceId] ?? 0) + 1;
      if (e.toSourceId != null) {
        useCount[e.toSourceId!] = (useCount[e.toSourceId!] ?? 0) + 1;
      }
    }
    final ranked = [...sources]
      ..sort((a, b) => (useCount[b.id] ?? 0).compareTo(useCount[a.id] ?? 0));
    const visibleN = 3;
    final visible = _accountsExpanded ? ranked : ranked.take(visibleN).toList();

    Widget row(IncomeSource s) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Row(
          children: [
            Text(s.icon, style: const TextStyle(fontSize: 13)),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                s.name,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: fg,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              formatMoney(s.balance),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: fg,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cardHeader(
          label: Text(
            'Sources (${ranked.length}) | Total',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: fg.withValues(alpha: 0.75),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          amount: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: fg.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 16,
                  color: fg.withValues(alpha: 0.9),
                ),
                const SizedBox(width: 6),
                Text(
                  '${deviceCurrencySymbol(context)}${formatMoney(totalMoney)}',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.2,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 2),

        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.zero,
            physics: _accountsExpanded
                ? const ClampingScrollPhysics()
                : const NeverScrollableScrollPhysics(),
            itemCount: visible.length,
            itemBuilder: (_, i) => row(visible[i]),
          ),
        ),
      ],
    );
  }

  /// The amount shrinks before it can run off a small screen.
  Widget _cardHeader({required Widget label, required Widget amount}) {
    return LayoutBuilder(
      builder: (_, box) => Row(
        children: [
          Expanded(child: label),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * 0.65),
            child: FittedBox(fit: BoxFit.scaleDown, child: amount),
          ),
        ],
      ),
    );
  }

  Widget _accountActivityLine(ColorScheme cs, List<LedgerEntry> acts) {
    final recent = acts.take(30).toList();
    return TutorialTarget(
      id: TutorialTargetIds.dashActivityStrip,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        color: cs.tertiaryContainer.withValues(alpha: 0.85),
        child: SizedBox(
          height: 18,
          child: Row(
            children: [
              Icon(
                Icons.swap_vert,
                size: 12,
                color: cs.onTertiaryContainer.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: AutoScroll(
                  controller: _activityScrollCtrl,
                  period: const Duration(seconds: 88),
                  curve: Curves.linear,
                  child: ListView.builder(
                    controller: _activityScrollCtrl,
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: recent.length,
                    itemBuilder: (_, i) {
                      final e = recent[i];
                      final isIncome = e.type == 'income';
                      final src = sources
                          .where((s) => s.id == e.sourceId)
                          .firstOrNull;
                      return Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (src != null) ...[
                              Text(
                                src.icon,
                                style: const TextStyle(fontSize: 11),
                              ),
                              const SizedBox(width: 2),
                            ],
                            Text(
                              '${isIncome ? "+" : "→"}${formatMoney(e.amount)}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: cs.onTertiaryContainer,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dueSection() {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Dues',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: Accents.orange,
              ),
            ),
            const Spacer(),
            Text(
              'Outstanding: ${formatMoney(totalDue)}',
              style: TextStyle(fontSize: 14, color: Accents.orange),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text('Recorded this month: ${formatMoney(_duesRecordedThisMonth)}'),
              if (_duesPaidThisMonth > 0)
                Text('Paid this month: ${formatMoney(_duesPaidThisMonth)}'),
              if (_duesCarriedOver > 0)
                Text('Unpaid from earlier months: ${formatMoney(_duesCarriedOver)}'),
            ],
          ),
        ),
        ..._dueSummaries.map((summary) {
          final e = summary.group;
          final cat = categories.where((c) => c.id == e.key.categoryId).firstOrNull;
          return Card(
            color: isDark
                ? Accents.darkCard(Accents.orange, const Color(0xFF2A1A00))
                : Accents.orange.shade50,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 2,
              ),
              leading: Text(
                cat?.icon ?? '📦',
                style: const TextStyle(fontSize: 24),
              ),
              title: Text(e.name, style: const TextStyle(fontSize: 15)),
              subtitle: Text(
                'Owed: ${formatMoney(e.remainingDue)}${summary.paid > 0 ? '\nPaid this month: ${formatMoney(summary.paid)}' : ''}',
                style: TextStyle(
                  fontSize: 12,
                  color: cs.onSurface.withValues(alpha: 0.6),
                ),
              ),
              onTap: () => _openDueHistory(e),
              onLongPress: e.entries.length == 1
                  ? () => _showDueActions(e.entries.single)
                  : () => _openDueHistory(e),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () => _showPayDialog(e, partial: false),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Accents.green,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Full',
                        style: TextStyle(
                          color: Accents.onAccent,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => _showPayDialog(e, partial: true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Accents.orange.shade700,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Partial',
                        style: TextStyle(
                          color: Accents.onAccent,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Future<void> _openDueHistory(DueGroup due) async {
    final category = categories.where((c) => c.id == due.key.categoryId).firstOrNull;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DueHistoryScreen(
          dueKey: due.key,
          name: due.name,
          categoryIcon: category?.icon ?? '📦',
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _showDueActions(LedgerEntry due) async {
    if (!mounted) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit, size: 24),
              title: const Text('Edit', style: TextStyle(fontSize: 17)),
              onTap: () => Navigator.pop(context, 'edit'),
            ),
            ListTile(
              leading: Icon(Icons.delete, size: 24, color: Accents.red),
              title: Text(
                'Remove',
                style: TextStyle(fontSize: 17, color: Accents.red),
              ),
              onTap: () => Navigator.pop(context, 'remove'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'edit') {
      final c = await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => AddEntryScreen(existing: due)),
      );
      if (c == true && mounted) _load();
    } else if (action == 'remove') {
      await DatabaseHelper.instance.deleteEntry(due.id!);
      if (!mounted) return;
      _load();
    }
  }

  bool _paymentDialogInFlight = false;

  Future<void> _showPayDialog(DueGroup due, {bool partial = false}) async {
    if (sources.isEmpty || _paymentDialogInFlight) return;
    _paymentDialogInFlight = true;
    try {
      final amount = partial
          ? await _askForPartialAmount(due)
          : due.remainingDue;
      if (amount == null || !mounted || sources.isEmpty) return;

      final db = DatabaseHelper.instance;
      final preferredId = partial
          ? await db.getPreferredDuePaymentSource(due)
          : null;
      if (!mounted || sources.isEmpty) return;

      final account = await _pickDuePaymentAccount(
        due: due,
        amount: amount,
        requireSelection: partial,
        preferredId: preferredId,
      );
      if (!mounted || account == null) return;
      await db.payDue(due.key, amount, account.id!);
      if (mounted) await _load();
    } finally {
      _paymentDialogInFlight = false;
    }
  }

  Future<int?> _askForPartialAmount(DueGroup due) {
    final formKey = GlobalKey<FormState>();
    var amount = 0;
    return showDialog<int>(
      context: context,
      requestFocus: true,
      builder: (ctx) {
        void advance() {
          final form = formKey.currentState;
          if (form == null || !form.validate()) return;
          form.save();
          FocusScope.of(ctx).unfocus();
          Navigator.pop(ctx, amount);
        }

        return AlertDialog(
          title: const Text('Partial payment', style: TextStyle(fontSize: 20)),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Remaining: ${formatMoney(due.remainingDue)}',
                    style: TextStyle(color: Accents.orange, fontSize: 16),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    autofocus: true,
                    textInputAction: TextInputAction.next,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [MoneyInputFormatter()],
                    style: const TextStyle(fontSize: 18),
                    validator: (text) {
                      final entered = parseCents(text);
                      if (entered == null || entered <= 0) {
                        return 'Enter an amount greater than zero';
                      }
                      if (entered > due.remainingDue) {
                        return 'Enter ${formatMoney(due.remainingDue)} or less';
                      }
                      return null;
                    },
                    onSaved: (text) => amount = parseCents(text)!,
                    onFieldSubmitted: (_) => advance(),
                    decoration: InputDecoration(
                      labelText: 'Amount to pay',
                      prefixIcon: amountPrefixIcon(ctx),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: advance,
              child: const Text('Choose account'),
            ),
          ],
        );
      },
    );
  }

  Future<IncomeSource?> _pickDuePaymentAccount({
    required DueGroup due,
    required int amount,
    required bool requireSelection,
    required int? preferredId,
  }) {
    final preferred = preferredId == null
        ? null
        : sources.where((source) => source.id == preferredId).firstOrNull;
    final paymentSources = [
      if (preferred != null) preferred,
      ...sources.where((source) => source.id != preferred?.id),
    ];
    IncomeSource? selected = requireSelection ? null : paymentSources.first;
    return showDialog<IncomeSource>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialog) {
          final colors = Theme.of(ctx).colorScheme;
          return AlertDialog(
            title: Text(
              requireSelection ? 'Choose an account' : 'Clear "${due.name}"',
              style: const TextStyle(fontSize: 20),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    requireSelection
                        ? 'Pay ${formatMoney(amount)} toward ${due.name}'
                        : 'Pay ${formatMoney(amount)} from:',
                  ),
                  const SizedBox(height: 10),
                  for (final source in paymentSources)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      color: source.id == selected?.id
                          ? Color(source.color).withValues(alpha: 0.2)
                          : colors.surfaceContainerHighest,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: source.id == selected?.id
                            ? BorderSide(color: Color(source.color), width: 2)
                            : BorderSide.none,
                      ),
                      child: ListTile(
                        leading: Text(
                          source.icon,
                          style: const TextStyle(fontSize: 22),
                        ),
                        title: Text(source.name),
                        subtitle: source.id == preferred?.id
                            ? const Text('Usually used')
                            : null,
                        trailing: Text(formatMoney(source.balance)),
                        selected: source.id == selected?.id,
                        onTap: () => setDialog(() => selected = source),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: selected == null
                    ? null
                    : () => Navigator.pop(ctx, selected),
                child: Text(requireSelection ? 'Pay' : 'Clear'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _inOutHotbar() {
    Widget tile({
      required IconData icon,
      required String label,
      required int cents,
      required Color color,
    }) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      // Light mode: saturated pastel solid bg with white iconography
      // and amount, matching the bottom-bar pastel + white pattern so
      // the dashboard reads as a single cohesive design system.
      // Dark mode keeps the dim tinted bg with on-color text since
      // saturated pastels would be too loud on the near-black scaffold.
      final bg = isDark
          ? color.withValues(alpha: 0.15)
          : Color.lerp(color, Colors.white, 0.18)!;
      final borderCol = isDark
          ? color.withValues(alpha: 0.45)
          : Color.lerp(color, Colors.white, 0.05)!;
      final fg = isDark ? color : Accents.onAccent;
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderCol, width: 1),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: fg),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: fg.withValues(alpha: 0.92),
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  formatMoney(cents),
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: fg,
                    letterSpacing: 0.2,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        tile(
          icon: Icons.arrow_downward_rounded,
          label: 'EARNED',
          cents: incomeThisMonth,
          color: Accents.green.shade600,
        ),
        const SizedBox(width: 10),
        tile(
          icon: Icons.arrow_upward_rounded,
          label: 'SPENT',
          cents: spentThisMonth,
          color: Accents.red.shade600,
        ),
      ],
    );
  }

  Widget _expenseSection() {
    final now = DateTime.now();
    final monthName = DateFormat('MMMM').format(now);
    final spentToday = entries
        .where((e) => DateUtils.isSameDay(e.date, now))
        .fold(0, (total, e) => total + e.clearedExpenseAmount);
    final cs = Theme.of(context).colorScheme;
    final lastUsed = <int, DateTime>{};
    final partialCategories = <int>{};
    final openDues = _dueSummaries.map((summary) => summary.group.key).toSet();
    for (final e in entries) {
      if (e.clearedExpenseAmount <= 0) continue;
      if (e.isDueExpense && openDues.contains(DueGroup.keyFor(e))) {
        partialCategories.add(e.categoryId);
      }
      final prev = lastUsed[e.categoryId];
      if (prev == null || e.date.isAfter(prev)) {
        lastUsed[e.categoryId] = e.date;
      }
    }
    final sortedCategories = [...categories]..sort((a, b) {
      final ad = lastUsed[a.id];
      final bd = lastUsed[b.id];
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return bd.compareTo(ad);
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Text(
                'Expenses for $monthName',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'Today: ${formatMoney(spentToday)}',
                style: TextStyle(fontSize: 14, color: Accents.red),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _inOutHotbar(),
        const SizedBox(height: 12),
        ...sortedCategories.map((c) {
          final total = _spentByCategory[c.id] ?? 0;
          if (total == 0) return const SizedBox.shrink();
          final hasPartialPayment = partialCategories.contains(c.id);
          return Card(
            color: hasPartialPayment
                ? DueColors.partialFill(context)
                : null,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 2,
              ),
              leading: Text(c.icon, style: const TextStyle(fontSize: 26)),
              title: Text(c.name, style: const TextStyle(fontSize: 16)),
              subtitle: hasPartialPayment
                  ? Text(
                      'Includes partial payments',
                      style: TextStyle(color: DueColors.partialText(context)),
                    )
                  : null,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatMoney(total),
                    style: TextStyle(
                      color: Accents.red,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: cs.onSurface.withValues(alpha: 0.4),
                  ),
                ],
              ),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CategoryDetailScreen(category: c),
                  ),
                );
                if (!mounted) return;
                _load();
              },
            ),
          );
        }),
        if (_spentByCategory.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text(
                'No spending this month',
                style: TextStyle(
                  color: cs.onSurface.withValues(alpha: 0.5),
                  fontSize: 15,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _bottomBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final expenseBg = Accents.expenseBackground;
    final expenseFg = Accents.expenseForeground;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _addExpense,
          // Upward swipe (anywhere on the bar) opens the menu sheet.
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) < -150) _openMenu();
          },
          child: SizedBox(
            height: 72,
            child: Container(
              decoration: BoxDecoration(
                color: expenseBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Grip indicator at the very top — visual cue for swipe up.
                  Positioned(
                    top: 6,
                    child: Container(
                      width: 36,
                      height: 3,
                      decoration: BoxDecoration(
                        color: expenseFg.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  PulsingGlowIcon(
                    icon: Icons.shopping_bag_outlined,
                    size: 34,
                    color: expenseFg,
                    // Light mode fg is white on pastel red; a white
                    // glow on a saturated bg reads as a brighter halo
                    // than re-glowing in the same shade as the icon.
                    // Dark mode keeps the dim red expenseFg as glow.
                    glowColor: isDark ? expenseFg : Accents.onAccent,
                    maxBlur: 16,
                    minOpacity: 0.30,
                    maxOpacity: 0.75,
                    duration: const Duration(milliseconds: 1600),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LeftRatioClipper extends CustomClipper<Rect> {
  final double ratio;
  const _LeftRatioClipper(this.ratio);
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * ratio.clamp(0.0, 1.0), size.height);
  @override
  bool shouldReclip(covariant _LeftRatioClipper old) => old.ratio != ratio;
}
