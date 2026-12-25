import 'package:flutter/material.dart';
import '../theme/accents.dart';
import 'package:intl/intl.dart';
import '../app.dart';
import '../data/database_helper.dart';
import '../data/settings_service.dart';
import '../models/category.dart';
import '../models/income_source.dart';
import '../models/ledger_entry.dart';
import '../widgets/category_icon.dart';
import '../utils/emoji_suggestions.dart';
import '../utils/currency_symbol.dart';
import '../utils/money_input.dart';
import '../utils/split_payment.dart';
import '../tutorial/learn_service.dart';
import '../tutorial/tutorial_ids.dart';
import '../tutorial/tutorial_service.dart';
import '../tutorial/tutorial_targets.dart';
import '../widgets/live_icon.dart';

class AddEntryScreen extends StatefulWidget {
  final LedgerEntry? existing;
  const AddEntryScreen({super.key, this.existing});

  @override
  State<AddEntryScreen> createState() => _AddEntryScreenState();
}

enum _Phase { paidOrDue, source, category, name, amount }

class _AddEntryScreenState extends State<AddEntryScreen>
    with TickerProviderStateMixin {
  String _status = 'paid';
  bool _statusChosen = false;
  IncomeSource? _src;

  /// Accounts that cover what [_src] cannot, in the order they are used.
  final List<IncomeSource> _extraSources = [];
  Category? _cat;
  String _name = '';
  int _amount = 0;
  late DateTime _date;

  _Phase _phase = _Phase.paidOrDue;
  List<IncomeSource> _sources = [];
  List<Category> _categories = [];
  List<String> _suggestions = [];

  final _nameCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();

  String? _amountError;
  final _nameFocus = FocusNode();
  final _amountFocus = FocusNode();
  final _scrollCtrl = ScrollController();
  final _nameSuggestionsKey = GlobalKey();
  final _sectionKeys = {for (final p in _Phase.values) p: GlobalKey()};

  final bool _onePage = entryStyleNotifier.value == EntryStyle.onePage;
  bool _saving = false;

  bool get _hasClearedDue => (widget.existing?.paidAmount ?? 0) > 0;

  @override
  void initState() {
    super.initState();
    _date = widget.existing?.date ?? DateTime.now();
    if (_onePage) _statusChosen = true;
    _loadData();
    _nameFocus.addListener(_onNameFocusChange);
    if (widget.existing == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (LearnService.instance.consumePendingDialog('expense')) {
          _runDialogTutorial();
        }
      });
    }
  }

  void _onNameFocusChange() {
    if (_onePage || !_nameFocus.hasFocus) return;
    _scheduleScrollToBottom();
  }

  void _scheduleScrollToBottom() {
    void doScroll() {
      if (!mounted) return;
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }

    Future<void>.delayed(const Duration(milliseconds: 250), doScroll);
    Future<void>.delayed(const Duration(milliseconds: 550), doScroll);
    Future<void>.delayed(const Duration(milliseconds: 900), doScroll);
  }

  bool _dialogTutorialInFlight = false;

  Future<void> _runDialogTutorial() async {
    if (_dialogTutorialInFlight) return;
    _dialogTutorialInFlight = true;
    try {
      await _runDialogTutorialChain();
    } finally {
      _dialogTutorialInFlight = false;
    }
  }

  Future<void> _runDialogTutorialChain() async {
    await _explain(
      _onePage
          ? TutorialIds.learnExpenseDialogOnePage
          : TutorialIds.learnExpenseDialogIntro,
    );
    if (!mounted) return;
    if (!_onePage) {
      // The other questions are explained as the user reaches them.
      _tourRunning = true;
      return _explainPhase(_phase);
    }
    for (final phase in _Phase.values) {
      final section = _sectionKeys[phase]!.currentContext;
      if (section == null || !section.mounted) continue;
      FocusScope.of(context).unfocus();
      await Scrollable.ensureVisible(
        section,
        alignment: 0.1,
        duration: const Duration(milliseconds: 260),
      );
      if (!mounted) return;
      await _explainPhase(phase);
      if (!mounted) return;
    }
  }

  bool _tourRunning = false;

  Future<void> _explain(String id) =>
      TutorialService.instance.show(context, id, force: true, forced: false);

  Future<void> _explainPhase(_Phase phase) async {
    await _explain(switch (phase) {
      _Phase.paidOrDue => TutorialIds.learnExpenseDialogPaidDue,
      _Phase.source => TutorialIds.learnExpenseDialogSource,
      _Phase.category => TutorialIds.learnExpenseDialogTag,
      _Phase.amount => TutorialIds.learnExpenseDialogAmount,
      _Phase.name => TutorialIds.learnExpenseDialogName,
    });
    if (_onePage || phase != _Phase.amount) return;
    // Step by step, the name is offered next to the amount.
    if (mounted && _phase == _Phase.amount && _name.isEmpty) {
      await _explain(TutorialIds.learnExpenseDialogName);
    }
  }

  @override
  void dispose() {
    _nameFocus.removeListener(_onNameFocusChange);
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _nameFocus.dispose();
    _amountFocus.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final db = DatabaseHelper.instance;
    _sources = await db.getActiveSources();
    _categories = await db.getCategoriesByUsage();

    if (widget.existing != null) {
      final e = widget.existing!;
      _status = e.status;
      _amount = e.amount;
      _name = e.name;
      _nameCtrl.text = _name;
      _amountCtrl.text = formatMoneyCompact(_amount);
      if (_sources.isNotEmpty) {
        _src =
            _sources.where((s) => s.id == e.sourceId).firstOrNull ??
            _sources.first;
      }
      if (_categories.isNotEmpty) {
        _cat =
            _categories.where((c) => c.id == e.categoryId).firstOrNull ??
            _categories.first;
        _suggestions = await db.getSuggestions(_cat!.id!);
      }
      _statusChosen = true;
      _phase = _Phase.amount;
    }
    if (mounted) setState(() {});
  }

  _Phase _nextOf(_Phase cur) {
    if (cur == _Phase.paidOrDue) {
      return _status == 'due' || _hasClearedDue
          ? _Phase.category
          : _Phase.source;
    }
    if (cur == _Phase.source) return _Phase.category;

    if (cur == _Phase.category) return _Phase.amount;
    if (cur == _Phase.name) return _Phase.amount;
    return _Phase.amount;
  }

  void _maybeTriggerTutorial(_Phase phase) {
    if (!mounted) return;
    if (_tourRunning) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _explainPhase(phase);
      });
      return;
    }
    String? tutorialId;

    switch (phase) {
      case _Phase.source:
        tutorialId = TutorialIds.entrySourcePicker;
        break;
      case _Phase.category:
        tutorialId = TutorialIds.entryCategoryIntro;
        break;
      case _Phase.amount:
        tutorialId = TutorialIds.entryAmountInput;
        break;
      case _Phase.name:
        tutorialId = TutorialIds.entryNameOptional;
        break;
      case _Phase.paidOrDue:
        break;
    }

    if (tutorialId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          TutorialService.instance.show(context, tutorialId!);
        }
      });
    }
  }

  _Phase _prevOf(_Phase cur) {
    if (cur == _Phase.amount) return _Phase.category;
    if (cur == _Phase.name) return _Phase.category;
    if (cur == _Phase.category) {
      return _status == 'due' || _hasClearedDue
          ? _Phase.paidOrDue
          : _Phase.source;
    }
    if (cur == _Phase.source) return _Phase.paidOrDue;
    return _Phase.paidOrDue;
  }

  /// The money the user can spend from [s]. An entry being edited gives its
  /// own amount back first.
  int _available(IncomeSource s) {
    final old = widget.existing;
    final refund = old != null && old.status == 'paid' && old.sourceId == s.id
        ? old.amount
        : 0;
    return s.balance + refund;
  }

  bool get _paysFromAccount => _status != 'due' && !_hasClearedDue;

  List<IncomeSource> get _payers => [if (_src != null) _src!, ..._extraSources];

  void _selectSource(IncomeSource s) {
    setState(() {
      _src = s;
      _extraSources.removeWhere((e) => e.id == s.id);
    });
  }

  void _advance() {
    if (_onePage) return;
    final next = _nextOf(_phase);
    setState(() => _phase = next);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (next == _Phase.name) _nameFocus.requestFocus();
      if (next == _Phase.amount) _amountFocus.requestFocus();
      _scrollToBottom();
    });
    _maybeTriggerTutorial(next);
  }

  void _editChip(_Phase target) {
    if (_onePage) {
      _showSection(target);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _phase = target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (target == _Phase.name) _nameFocus.requestFocus();
      if (target == _Phase.amount) _amountFocus.requestFocus();
      _scrollToBottom();
    });
  }

  void _showSection(_Phase target) {
    FocusScope.of(context).unfocus();
    final section = _sectionKeys[target]!.currentContext;
    if (section == null) return;
    Scrollable.ensureVisible(
      section,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
    if (target == _Phase.name) _nameFocus.requestFocus();
    if (target == _Phase.amount) _amountFocus.requestFocus();
  }

  bool _back() {
    if (_onePage || _phase == _Phase.paidOrDue) return false;
    FocusScope.of(context).unfocus();
    setState(() => _phase = _prevOf(_phase));
    return true;
  }

  void _scrollToBottom() {
    if (!_scrollCtrl.hasClients) return;
    _scrollCtrl.animateTo(
      _scrollCtrl.position.maxScrollExtent,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  void _ensureFieldVisible(BuildContext ctx) {
    if (_onePage) return;
    Future<void>.delayed(const Duration(milliseconds: 320), () {
      if (!mounted) return;
      final suggestCtx = _nameSuggestionsKey.currentContext;
      if (suggestCtx != null && suggestCtx.mounted) {
        Scrollable.ensureVisible(
          suggestCtx,
          alignment: 1.0,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
        return;
      }
      if (ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.05,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    _saving = true;
    try {
      await _checkAndSave();
    } finally {
      _saving = false;
    }
  }

  Future<void> _checkAndSave() async {
    _amount = parseCents(_amountCtrl.text) ?? 0;
    if (_paysFromAccount && _src == null) {
      _snack('Pick which account you paid from.');
      if (_onePage) _showSection(_Phase.source);
      return;
    }
    if (_cat == null) {
      _snack('Pick a tag for this expense.');
      if (_onePage) _showSection(_Phase.category);
      return;
    }
    if (_amount <= 0) {
      setState(() => _amountError = 'Enter an amount');
      if (_onePage) {
        _showSection(_Phase.amount);
      } else {
        _amountFocus.requestFocus();
      }
      return;
    }
    if (_amountError != null) setState(() => _amountError = null);

    final old = widget.existing;
    final db = DatabaseHelper.instance;
    LedgerEntry entry(int sourceId, int amount, {int? id}) => LedgerEntry(
      id: id,
      type: 'expense',
      categoryId: _cat!.id!,
      sourceId: sourceId,
      amount: amount,
      name: _name.isEmpty ? _cat!.name : _name,
      date: _date,
      status: _status,
      billTemplateId: old?.billTemplateId,
      note: old?.note ?? '',
    );

    if (_hasClearedDue) {
      final paid = old!.paidAmount;
      if (_amount < paid) {
        setState(
          () => _amountError = '${formatMoney(paid)} has already been paid',
        );
        return;
      }
      final saved = await db.updateDueWithPayments(
        entry(old.sourceId, _amount, id: old.id),
      );
      if (!mounted) return;
      if (!saved) {
        _snack('This due changed. Reopen it to edit the latest amount.');
        return;
      }
    } else {
      final List<LedgerEntry> parts;
      if (_status == 'due') {
        parts = [entry(_sources.firstOrNull?.id ?? 1, _amount)];
      } else {
        final payers = _payers;
        final shares = splitPayment(_amount, payers.map(_available).toList());
        parts = [
          for (var i = 0; i < payers.length; i++)
            if (shares[i] > 0) entry(payers[i].id!, shares[i]),
        ];
      }
      await db.savePurchase(parts, replacing: old?.id);
    }
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _onePage || _phase == _Phase.paidOrDue,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          leadingWidth: 96,
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, size: 28),
                onPressed: () {
                  if (!_back()) Navigator.pop(context);
                },
              ),

              Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(
                  Icons.shopping_bag_outlined,
                  size: 26,
                  color: Accents.expense,
                ),
              ),
            ],
          ),
          title: Text(
            widget.existing == null ? 'Add Expense' : 'Edit Expense',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          actions: [
            IconButton(
              tooltip: 'Discard and close',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close, size: 26),
            ),
            IconButton(
              tooltip: 'Tap to learn this dialog',
              onPressed: _runDialogTutorial,
              icon: PulsingGlowIcon(
                icon: Icons.school_outlined,
                size: 24,
                color: Accents.learn,
                glowColor: Accents.learn,
                maxBlur: 14,
                minOpacity: 0.30,
                maxOpacity: 0.75,
                duration: Duration(milliseconds: 1300),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              _progressBubbles(),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: _onePage ? _buildOnePage() : _buildBody(),
                ),
              ),
              if (_onePage || _phase == _Phase.amount || _phase == _Phase.name)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: _primaryButton(
                    widget.existing == null ? 'Save' : 'Update',
                    _submit,
                    big: true,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _progressBubbles() {
    final cs = Theme.of(context).colorScheme;

    final phases = _status == 'due' || _hasClearedDue
        ? [_Phase.paidOrDue, _Phase.category, _Phase.amount, _Phase.name]
        : [
            _Phase.paidOrDue,
            _Phase.source,
            _Phase.category,
            _Phase.amount,
            _Phase.name,
          ];

    Widget bubble(_Phase p) {
      final idx = phases.indexOf(p);
      final curIdx = phases.indexOf(_phase);
      final completed = _onePage
          ? _isPhaseFilled(p)
          : idx < curIdx || (idx == curIdx && _isPhaseFilled(p));
      final isCurrent = _onePage
          ? p == phases.where((x) => !_isPhaseFilled(x)).firstOrNull
          : idx == curIdx;

      Widget inner;
      if (completed) {
        inner = _bubbleIcon(p);
      } else if (isCurrent) {
        inner = Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: cs.primary, width: 2.5),
          ),
        );
      } else {
        inner = Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: cs.surfaceContainerHighest,
            border: Border.all(color: cs.outline),
          ),
        );
      }

      Color completedBg() {
        switch (p) {
          case _Phase.category:
            return Accents.purple.withValues(alpha: 0.18);
          case _Phase.source:
            return Accents.green.withValues(alpha: 0.18);
          case _Phase.amount:
            return Accents.red.withValues(alpha: 0.15);
          case _Phase.name:
            return Accents.indigo.withValues(alpha: 0.15);
          case _Phase.paidOrDue:
            return cs.primaryContainer;
        }
      }

      return GestureDetector(
        onTap: _onePage || completed ? () => _editChip(p) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 44,
          height: 44,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: completed ? completedBg() : Colors.transparent,
          ),
          child: Center(child: inner),
        ),
      );
    }

    final widgets = <Widget>[];
    for (int i = 0; i < phases.length; i++) {
      widgets.add(bubble(phases[i]));
      if (i < phases.length - 1) {
        widgets.add(
          Container(
            width: 14,
            height: 2,
            color: cs.outline.withValues(alpha: 0.4),
          ),
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: widgets,
      ),
    );
  }

  bool _isPhaseFilled(_Phase p) {
    switch (p) {
      case _Phase.paidOrDue:
        return _statusChosen;
      case _Phase.source:
        return _src != null;
      case _Phase.category:
        return _cat != null;
      case _Phase.name:
        return _name.isNotEmpty;
      case _Phase.amount:
        return _amount > 0;
    }
  }

  Widget _bubbleIcon(_Phase p) {
    switch (p) {
      case _Phase.paidOrDue:
        return Text(
          _status == 'due' ? '📝' : '✅',
          style: const TextStyle(fontSize: 22),
        );
      case _Phase.source:
        return Text(_src?.icon ?? '?', style: const TextStyle(fontSize: 22));
      case _Phase.category:
        if (_cat == null) return const Icon(Icons.help_outline, size: 22);
        return RawCategoryIcon(icon: _cat!.icon, color: _cat!.color, size: 18);
      case _Phase.name:
        return Icon(Icons.label_outline, size: 20, color: Accents.indigo);
      case _Phase.amount:
        return Icon(
          Icons.shopping_bag_outlined,
          size: 20,
          color: Accents.expense,
        );
    }
  }

  Widget _buildBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_phase == _Phase.paidOrDue) _datePickerCard(),

        ..._completedChips(),

        const SizedBox(height: 8),

        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.05),
                end: Offset.zero,
              ).animate(anim),
              child: child,
            ),
          ),
          child: Container(key: ValueKey(_phase), child: _activeInput()),
        ),
      ],
    );
  }

  void _submit() {
    _name = _nameCtrl.text.trim();
    _save();
  }

  /// Every step at once, in the same order as step by step.
  Widget _buildOnePage() {
    Widget section(_Phase phase, Widget child) => Padding(
      key: _sectionKeys[phase],
      padding: const EdgeInsets.only(bottom: 24),
      child: child,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _datePickerCard(),
        section(_Phase.paidOrDue, _paidOrDueToggle()),
        if (_paysFromAccount) section(_Phase.source, _inSource()),
        section(_Phase.category, _inCategory()),
        section(
          _Phase.amount,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _question('How much?'),
              TutorialTarget(
                id: TutorialTargetIds.entryAmountField,
                child: _amountField(autofocus: false, hero: true),
              ),
              _funding(),
            ],
          ),
        ),
        section(
          _Phase.name,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _question('What was it for? (optional)'),
              TutorialTarget(
                id: TutorialTargetIds.entryNameChip,
                child: _nameField(autofocus: false),
              ),
              const SizedBox(height: 14),
              ..._nameSuggestions(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _question(String text) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 10),
    child: Text(
      text,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      textAlign: TextAlign.center,
    ),
  );

  Widget _paidOrDueToggle() {
    if (_hasClearedDue) {
      return Text(
        '${formatMoney(widget.existing!.paidAmount)} already paid',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      );
    }
    return TutorialTarget(
      id: TutorialTargetIds.entryPaidDue,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: 'paid', label: Text('✅ Paid')),
          ButtonSegment(value: 'due', label: Text('📝 Due / Owe')),
        ],
        selected: {_status},
        onSelectionChanged: (v) => setState(() => _status = v.first),
      ),
    );
  }

  /// What the chosen account has, and who covers the rest when it is short.
  Widget _funding() {
    if (!_paysFromAccount || _src == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final payers = _payers;
    final available = payers.map(_available).toList();
    final shares = splitPayment(_amount, available);
    final short = shares.last - available.last;
    final isShort = _amount > 0 && short > 0;
    final others = _sources
        .where((s) => !payers.any((p) => p.id == s.id) && _available(s) > 0)
        .toList();

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < payers.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Text(payers[i].icon, style: const TextStyle(fontSize: 20)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          payers[i].name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${formatMoney(available[i])} available',
                          style: TextStyle(
                            fontSize: 14,
                            color: cs.onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (payers.length > 1)
                    Text(
                      'pays ${formatMoney(shares[i])}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (i > 0)
                    IconButton(
                      tooltip: 'Remove ${payers[i].name}',
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () =>
                          setState(() => _extraSources.removeAt(i - 1)),
                    ),
                ],
              ),
            ),
          if (isShort)
            Text(
              '${formatMoney(short)} more than '
              '${payers.length == 1 ? '${payers.first.name} has' : 'these accounts have'}'
              '${others.isEmpty ? '. No other account has money to cover it.' : ''}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: cs.error,
              ),
            ),
          if (isShort && others.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _addPayer(others),
                icon: const Icon(Icons.add),
                label: const Text('Pay the rest from another account'),
              ),
            ),
          if (payers.length > 1 && !isShort)
            Text(
              'Saved as one entry per account.',
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurface.withValues(alpha: 0.7),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _addPayer(List<IncomeSource> others) async {
    final picked = await showDialog<IncomeSource>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Pay the rest from'),
        children: [
          for (final s in others)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, s),
              child: Row(
                children: [
                  Text(s.icon, style: const TextStyle(fontSize: 22)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(s.name)),
                  Text(formatMoney(_available(s))),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked != null && mounted) setState(() => _extraSources.add(picked));
  }

  Widget _datePickerCard() {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: _pickDate,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: cs.surfaceContainerHighest,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.calendar_today,
                size: 18,
                color: cs.onSurface.withValues(alpha: 0.6),
              ),
              const SizedBox(width: 10),
              Text(
                DateFormat('EEE, dd MMM yyyy').format(_date),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _completedChips() {
    final out = <Widget>[];

    if (_phase != _Phase.paidOrDue) {
      out.add(
        _chip(
          emoji: _status == 'due' ? '📝' : '✅',
          label: _status == 'due' ? 'Due / Owe' : 'Paid',
          onTap: () => _editChip(_Phase.paidOrDue),
        ),
      );
    }

    if (_status != 'due' &&
        !_hasClearedDue &&
        _phase.index > _Phase.source.index &&
        _src != null) {
      out.add(
        _chip(
          emoji: _src!.icon,
          label: _src!.name,
          onTap: () => _editChip(_Phase.source),
        ),
      );
    }

    if (_phase.index > _Phase.category.index && _cat != null) {
      out.add(
        _chip(
          widget: RawCategoryIcon(
            icon: _cat!.icon,
            color: _cat!.color,
            size: 16,
          ),
          label: _cat!.name,
          onTap: () => _editChip(_Phase.category),
        ),
      );
    }

    if (_name.isNotEmpty) {
      out.add(
        _chip(emoji: '🏷️', label: _name, onTap: () => _editChip(_Phase.name)),
      );
    }

    return out;
  }

  Widget _chip({
    String? emoji,
    Widget? widget,
    required String label,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: cs.primary.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                if (widget != null) widget,
                if (emoji != null)
                  Text(emoji, style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: cs.onPrimaryContainer,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  Icons.edit_outlined,
                  size: 16,
                  color: cs.onPrimaryContainer.withValues(alpha: 0.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _activeInput() {
    switch (_phase) {
      case _Phase.paidOrDue:
        return _inPaidOrDue();
      case _Phase.source:
        return _inSource();
      case _Phase.category:
        return _inCategory();
      case _Phase.name:
        return _inName();
      case _Phase.amount:
        return _inAmount();
    }
  }

  Widget _inPaidOrDue() {
    if (_hasClearedDue) {
      return _bigOption(
        icon: '✅',
        label: '${formatMoney(widget.existing!.paidAmount)} already paid',
        subtitle: 'Continue editing',
        onTap: _advance,
      );
    }
    return TutorialTarget(
      id: TutorialTargetIds.entryPaidDue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 16),
            child: Text(
              'Is this paid or do you owe it?',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
          ),
          _bigOption(
            icon: '✅',
            label: 'Paid',
            subtitle: 'Already spent the money',
            onTap: () {
              setState(() {
                _status = 'paid';
                _statusChosen = true;
              });
              _advance();
            },
          ),
          const SizedBox(height: 12),
          _bigOption(
            icon: '📝',
            label: 'Due / Owe',
            subtitle: 'Will pay later',
            onTap: () {
              setState(() {
                _status = 'due';
                _statusChosen = true;
              });
              _advance();
            },
          ),
        ],
      ),
    );
  }

  Widget _inSource() {
    final cs = Theme.of(context).colorScheme;
    return TutorialTarget(
      id: TutorialTargetIds.entrySourcePicker,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 10),
            child: Text(
              'Which income source?',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
          ),
          if (_sources.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'No income sources yet. Add one from Menu → Income Sources.',
                style: TextStyle(color: cs.onSurface.withValues(alpha: 0.6)),
              ),
            ),
          ..._sources.map((s) {
            final isSel = _src?.id == s.id;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    _selectSource(s);
                    _advance();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: isSel
                          ? Color(s.color).withValues(alpha: 0.18)
                          : cs.surfaceContainerHighest,
                      border: isSel
                          ? Border.all(color: Color(s.color), width: 2)
                          : Border.all(
                              color: cs.outline.withValues(alpha: 0.4),
                            ),
                    ),
                    child: Row(
                      children: [
                        Text(s.icon, style: const TextStyle(fontSize: 26)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.name,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                formatMoney(_available(s)),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: cs.onSurface.withValues(alpha: 0.55),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _inCategory() {
    return TutorialTarget(
      id: TutorialTargetIds.entryCategoryPicker,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 10),
            child: Text(
              'Which tag?',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
          ),
          LayoutBuilder(
            builder: (ctx, c) {
              final tileSize = ((c.maxWidth - 20) / 3).clamp(80.0, 140.0);
              return ValueListenableBuilder<String>(
                valueListenable: handednessNotifier,
                builder: (_, hand, _) => Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: hand == 'left'
                      ? WrapAlignment.start
                      : WrapAlignment.end,
                  children: _categoryTiles(tileSize),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _categoryTiles(double tileSize) {
    final cs = Theme.of(context).colorScheme;
    final sorted = List<Category>.from(_categories.reversed);
    final widgets = <Widget>[];

    widgets.add(
      SizedBox(
        width: tileSize,
        height: tileSize,
        child: GestureDetector(
          onTap: _addNewCategory,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: cs.surfaceContainerHighest,
              border: Border.all(color: cs.outline),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.add,
                  size: 30,
                  color: cs.onSurface.withValues(alpha: 0.5),
                ),
                const SizedBox(height: 4),
                Text(
                  'New',
                  style: TextStyle(
                    fontSize: 13,
                    color: cs.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    for (final c in sorted) {
      widgets.add(
        SizedBox(
          width: tileSize,
          height: tileSize,
          child: GestureDetector(
            onTap: () async {
              setState(() => _cat = c);
              final suggestions = await DatabaseHelper.instance.getSuggestions(
                c.id!,
              );
              if (!mounted || _cat?.id != c.id) return;
              setState(() => _suggestions = suggestions);
              _advance();
            },
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: _onePage && _cat?.id == c.id
                    ? cs.primaryContainer
                    : cs.surfaceContainerHighest,
                border: _onePage && _cat?.id == c.id
                    ? Border.all(color: cs.primary, width: 2)
                    : null,
              ),
              padding: const EdgeInsets.all(6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  RawCategoryIcon(icon: c.icon, color: c.color, size: 26),
                  const SizedBox(height: 6),
                  Text(
                    c.name,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return widgets;
  }

  Widget _inName() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _question('What was it for?'),
        _amountField(autofocus: false, hero: false),
        _funding(),
        const SizedBox(height: 14),
        _nameField(autofocus: true),
        const SizedBox(height: 14),
        ..._nameSuggestions(),
      ],
    );
  }

  Widget _nameField({required bool autofocus}) {
    return Builder(
      builder: (fieldCtx) => TextField(
        controller: _nameCtrl,
        focusNode: _nameFocus,
        autofocus: autofocus,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        style: const TextStyle(fontSize: 17),
        onTap: () => _ensureFieldVisible(fieldCtx),
        onChanged: _onePage ? (v) => setState(() => _name = v.trim()) : null,
        onSubmitted: (v) {
          setState(() => _name = v.trim());
          if (_onePage) return;
          _commitFromName();
        },
        decoration: const InputDecoration(
          labelText: 'Name',
          hintText: 'e.g. Lunch, Bus fare, Groceries',
          border: OutlineInputBorder(),
        ),
      ),
    );
  }

  List<Widget> _nameSuggestions() {
    final cs = Theme.of(context).colorScheme;
    return [
      if (_suggestions.isNotEmpty) ...[
        ValueListenableBuilder<String>(
          valueListenable: handednessNotifier,
          builder: (_, hand, _) => Align(
            alignment: hand == 'left'
                ? Alignment.centerLeft
                : Alignment.centerRight,
            child: Text(
              'Suggestions from past entries:',
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<String>(
          valueListenable: handednessNotifier,
          builder: (_, hand, _) => Wrap(
            key: _nameSuggestionsKey,
            spacing: 8,
            runSpacing: 8,
            alignment: hand == 'left' ? WrapAlignment.start : WrapAlignment.end,
            children: _suggestions.reversed
                .map(
                  (s) => GestureDetector(
                    onTap: () {
                      _nameCtrl.text = s;
                      setState(() => _name = s);
                      if (!_onePage) _commitFromName();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: cs.primaryContainer.withValues(alpha: 0.3),
                        border: Border.all(
                          color: cs.primary.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        s,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    ];
  }

  Widget _inAmount() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 4, bottom: 10),
          child: Text(
            'How much?',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
        ),
        TutorialTarget(
          id: TutorialTargetIds.entryAmountField,
          child: _amountField(autofocus: true, hero: true),
        ),
        _funding(),
        const SizedBox(height: 16),

        _optionalNameChip(),
      ],
    );
  }

  Widget _amountField({required bool autofocus, required bool hero}) {
    final cs = Theme.of(context).colorScheme;
    final fs = hero ? 28.0 : 22.0;
    return TextField(
      controller: _amountCtrl,
      focusNode: _amountFocus,
      autofocus: autofocus,
      // Keeps the balance under the field above the keyboard.
      scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 160),
      keyboardType: const TextInputType.numberWithOptions(
        signed: false,
        decimal: true,
      ),
      inputFormatters: [MoneyInputFormatter()],
      style: TextStyle(
        fontSize: fs,
        fontWeight: FontWeight.w800,
        color: cs.primary,
      ),
      textAlign: TextAlign.center,
      textInputAction: TextInputAction.next,
      onChanged: (v) => setState(() {
        _amount = parseCents(v) ?? 0;
        if (_amount > 0) _amountError = null;
      }),
      onSubmitted: (_) {
        final amt = parseCents(_amountCtrl.text) ?? 0;
        if (amt <= 0) {
          setState(() => _amountError = 'Enter an amount');
          return;
        }

        if (!_onePage && _phase != _Phase.name) {
          _editChip(_Phase.name);
        } else {
          _nameFocus.requestFocus();
        }
      },
      decoration: InputDecoration(
        labelText: 'Amount',
        errorText: _amountError,
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 14, right: 8),
          child: Center(
            widthFactor: 1,
            child: Text(
              deviceCurrencySymbol(context),
              style: TextStyle(
                fontSize: fs,
                fontWeight: FontWeight.w700,
                color: cs.primary.withValues(alpha: 0.7),
              ),
            ),
          ),
        ),
        border: const OutlineInputBorder(),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: cs.primary, width: 2),
        ),
      ),
    );
  }

  void _commitFromName() {
    final amt = parseCents(_amountCtrl.text) ?? 0;
    if (amt <= 0) {
      setState(() => _amountError = 'Enter an amount');
      _amountFocus.requestFocus();
      return;
    }
    _save();
  }

  Widget _optionalNameChip() {
    final cs = Theme.of(context).colorScheme;
    if (_name.isNotEmpty) {
      return const SizedBox.shrink();
    }
    return TutorialTarget(
      id: TutorialTargetIds.entryNameChip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),

          onTap: () => _editChip(_Phase.name),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: cs.surfaceContainerHighest,
              border: Border.all(
                color: cs.outline.withValues(alpha: 0.4),
                style: BorderStyle.solid,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.edit_outlined,
                  size: 16,
                  color: cs.onSurface.withValues(alpha: 0.55),
                ),
                const SizedBox(width: 8),
                Text(
                  'Name it (optional)',
                  style: TextStyle(
                    fontSize: 14,
                    color: cs.onSurface.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bigOption({
    required String icon,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: cs.primaryContainer.withValues(alpha: 0.6),
            border: Border.all(color: cs.primary.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Text(icon, style: const TextStyle(fontSize: 34)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: cs.onPrimaryContainer.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios,
                size: 18,
                color: cs.onPrimaryContainer.withValues(alpha: 0.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _primaryButton(String label, VoidCallback onTap, {bool big = false}) {
    return SizedBox(
      width: double.infinity,
      height: big ? 58 : 50,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: big ? 18 : 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Future<void> _addNewCategory() async {
    final nameCtrl = TextEditingController();
    final iconCtrl = TextEditingController();
    const suggested = [
      '🍔',
      '🍕',
      '☕',
      '🍺',
      '🍰',
      '🍜',
      '🥗',
      '🍎',
      '🚕',
      '🚌',
      '🚗',
      '⛽',
      '✈️',
      '🚂',
      '🛵',
      '🚲',
      '🏠',
      '⚡',
      '💡',
      '🚰',
      '🔥',
      '🛋️',
      '🧹',
      '📶',
      '🎮',
      '🎬',
      '🎵',
      '📺',
      '🎨',
      '🎭',
      '🎸',
      '📷',
      '🛒',
      '👕',
      '👟',
      '💄',
      '🎁',
      '🛍️',
      '💎',
      '🕶️',
      '💊',
      '🏥',
      '🦷',
      '💪',
      '🧘',
      '🏃',
      '🩺',
      '🧴',
      '📚',
      '✏️',
      '💼',
      '🎓',
      '📝',
      '💻',
      '📊',
      '📞',
      '💰',
      '💳',
      '💵',
      '📱',
      '🧾',
      '🔧',
      '🐶',
      '🎯',
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, sl) => AlertDialog(
          title: const Center(
            child: Text('New tag', style: TextStyle(fontSize: 20)),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    style: const TextStyle(fontSize: 17),
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Pick an emoji (optional):',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 6),

                  if (iconCtrl.text.isNotEmpty &&
                      suggestionsForEmoji(iconCtrl.text).isNotEmpty) ...[
                    ValueListenableBuilder<String>(
                      valueListenable: handednessNotifier,
                      builder: (_, hand, _) => Align(
                        alignment: hand == 'left'
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        child: Text(
                          'Quick names for ${iconCtrl.text}:',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(
                              ctx,
                            ).colorScheme.onSurface.withValues(alpha: 0.7),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ValueListenableBuilder<String>(
                      valueListenable: handednessNotifier,
                      builder: (_, hand, _) => Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        alignment: hand == 'left'
                            ? WrapAlignment.start
                            : WrapAlignment.end,
                        children: suggestionsForEmoji(iconCtrl.text).map((s) {
                          final exists = _categories.any(
                            (c) => c.name.toLowerCase() == s.toLowerCase(),
                          );
                          if (exists) return const SizedBox.shrink();
                          return GestureDetector(
                            onTap: () {
                              nameCtrl.text = s;
                              Navigator.pop(ctx, true);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(ctx)
                                    .colorScheme
                                    .primaryContainer
                                    .withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Theme.of(
                                    ctx,
                                  ).colorScheme.primary.withValues(alpha: 0.5),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    iconCtrl.text,
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    s,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: Theme.of(
                                        ctx,
                                      ).colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  Icon(
                                    Icons.add_circle,
                                    size: 13,
                                    color: Theme.of(ctx).colorScheme.primary,
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Container(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: suggested.map((e) {
                          final isSel = iconCtrl.text == e;
                          return GestureDetector(
                            onTap: () => sl(() {
                              iconCtrl.text = isSel ? '' : e;
                            }),
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: isSel
                                    ? Theme.of(ctx).colorScheme.primary
                                          .withValues(alpha: 0.2)
                                    : Theme.of(
                                        ctx,
                                      ).colorScheme.surfaceContainerHighest,
                                border: isSel
                                    ? Border.all(
                                        color: Theme.of(
                                          ctx,
                                        ).colorScheme.primary,
                                        width: 2,
                                      )
                                    : null,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                e,
                                style: const TextStyle(fontSize: 22),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Leave blank to use the first letter',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(
                        ctx,
                      ).colorScheme.onSurface.withValues(alpha: 0.55),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final catName = nameCtrl.text.trim();
    if (catName.isEmpty) {
      if (!mounted) return;
      _snack('Tag name cannot be empty.');
      return;
    }
    if (_categories.any((c) => c.name.toLowerCase() == catName.toLowerCase())) {
      if (!mounted) return;
      _snack('A tag named "$catName" already exists.');
      return;
    }
    final rawIcon = iconCtrl.text.trim();
    final catIcon = rawIcon.isEmpty ? catName[0].toUpperCase() : rawIcon;
    int? catColor;
    if (catIcon.length == 1 && RegExp(r'[A-Z]').hasMatch(catIcon)) {
      const palette = [
        0xFF4CAF50,
        0xFF2196F3,
        0xFFFF9800,
        0xFF9C27B0,
        0xFFE91E63,
        0xFF00BCD4,
        0xFFFF5722,
        0xFF795548,
        0xFF607D8B,
        0xFF009688,
        0xFFCDDC39,
        0xFF3F51B5,
      ];
      final usedColors = _categories
          .where((x) => x.icon == catIcon)
          .map((x) => x.color ?? 0)
          .toSet();
      catColor = palette.firstWhere(
        (col) => !usedColors.contains(col),
        orElse: () => palette[_categories.length % palette.length],
      );
    }
    final newId = await DatabaseHelper.instance.insertCategory(
      Category(name: catName, icon: catIcon, color: catColor),
    );
    _categories = await DatabaseHelper.instance.getCategoriesByUsage();
    _cat =
        _categories.where((x) => x.id == newId).firstOrNull ??
        _categories.first;
    _suggestions = await DatabaseHelper.instance.getSuggestions(_cat!.id!);
    if (!mounted) return;
    setState(() {});
    _advance();
  }
}
