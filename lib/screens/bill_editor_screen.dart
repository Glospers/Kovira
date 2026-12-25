import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app.dart';
import '../data/database_helper.dart';
import '../data/settings_service.dart';
import '../models/bill_template.dart';
import '../models/category.dart';
import '../models/income_source.dart';
import '../theme/accents.dart';
import '../widgets/form_dialog.dart';
import '../tutorial/tutorial_ids.dart';
import '../tutorial/tutorial_service.dart';
import '../tutorial/tutorial_targets.dart';
import '../utils/bill_schedule.dart';
import '../utils/currency_symbol.dart';
import '../utils/emoji_suggestions.dart';
import '../utils/money_input.dart';
import '../utils/notif_permission.dart';
import '../widgets/category_icon.dart';
import '../widgets/emoji_picker_sheet.dart';

const billIconPalette = [
  '🧾', '💡', '⚡', '🚰', '🔥', '📶', '📺', '🌐', //
  '🏠', '🏢', '🚗', '⛽', '📱', '☎️', '🎓', '📚',
  '💳', '💰', '💊', '🏥', '🍽️', '🛒', '🎮', '🎬',
  '🏋️', '🧘', '🎵', '💼', '🧹', '🔧', '🐶', '✂️',
];

enum _Step { details, schedule, tag }

/// Creates or edits a bill, either step by step or on a single page.
class BillEditorScreen extends StatefulWidget {
  final BillTemplate? existing;

  /// Opens the new-tag dialog and returns the id of the tag it made.
  final Future<int?> Function() onCreateTag;

  const BillEditorScreen({super.key, this.existing, required this.onCreateTag});

  @override
  State<BillEditorScreen> createState() => _BillEditorScreenState();
}

class _BillEditorScreenState extends State<BillEditorScreen> {
  final _nameCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _nameFocus = FocusNode();
  final _amountFocus = FocusNode();
  final _scrollCtrl = ScrollController();

  final bool _onePage = entryStyleNotifier.value == EntryStyle.onePage;
  final _sectionKeys = {for (final s in _Step.values) s: GlobalKey()};
  _Step _step = _Step.details;

  String _icon = '🧾';
  bool _isFixed = true;
  BillCadence _cadence = BillCadence.monthly;
  int? _tagId;
  bool _autoPay = false;
  int? _sourceId;
  int _monthDay = DateTime.now().day;
  int _weekday = DateTime.now().weekday;
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);

  List<Category> _tags = [];
  List<IncomeSource> _sources = [];
  String? _nameError;
  String? _amountError;
  bool _saving = false;

  bool get _canAutoPay => _isFixed && _cadence != BillCadence.onDemand;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _nameCtrl.text = e.name;
      _amountCtrl.text = e.amount > 0 ? formatMoneyCompact(e.amount) : '';
      _icon = e.icon.isEmpty ? '🧾' : e.icon;
      _isFixed = e.isFixed;
      _cadence = e.cadence;
      _tagId = e.categoryId;
      _autoPay = e.autoPay;
      _sourceId = e.sourceId == 0 ? null : e.sourceId;
      _time = TimeOfDay(hour: e.payMinute ~/ 60, minute: e.payMinute % 60);
      final day = e.payDay;
      if (day != null) {
        e.cadence == BillCadence.weekly ? _weekday = day : _monthDay = day;
      }
    }
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _nameFocus.dispose();
    _amountFocus.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final tags = await DatabaseHelper.instance.getCategories();
    final sources = await DatabaseHelper.instance.getActiveSources();
    if (!mounted) return;
    setState(() {
      _tags = tags;
      _sources = sources;
      if (!tags.any((t) => t.id == _tagId)) {
        _tagId =
            (tags.where((t) => t.name == 'Bills').firstOrNull ??
                    tags.firstOrNull)
                ?.id;
      }
      if (!sources.any((s) => s.id == _sourceId)) {
        _sourceId = sources.firstOrNull?.id;
      }
    });
  }

  bool _checkDetails() {
    final amount = parseCents(_amountCtrl.text) ?? 0;
    setState(() {
      _nameError = _nameCtrl.text.trim().isEmpty
          ? 'Give the bill a name'
          : null;
      _amountError = _isFixed && amount <= 0 ? 'Enter an amount' : null;
    });
    if (_nameError != null) {
      _nameFocus.requestFocus();
    } else if (_amountError != null) {
      _amountFocus.requestFocus();
    }
    return _nameError == null && _amountError == null;
  }

  void _goTo(_Step step) {
    FocusScope.of(context).unfocus();
    setState(() => _step = step);
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
  }

  bool _explainAutoPay = false;

  Future<void> _showAutoPayTip() async {
    if (!_explainAutoPay) return;
    _explainAutoPay = false;
    await WidgetsBinding.instance.endOfFrame;
    final section = _sectionKeys[_Step.schedule]!.currentContext;
    if (section == null || !section.mounted) return;
    await Scrollable.ensureVisible(
      section,
      alignment: 0.1,
      duration: const Duration(milliseconds: 260),
    );
    if (!mounted) return;
    await TutorialService.instance.show(
      context,
      TutorialIds.learnBillDialogAutoPay,
      force: true,
      forced: false,
    );
  }

  void _next() {
    if (_step == _Step.details && !_checkDetails()) return;
    if (_step == _Step.tag) {
      _save();
      return;
    }
    _goTo(_Step.values[_step.index + 1]);
    if (_step == _Step.schedule) _showAutoPayTip();
  }

  /// Returns false when there is no earlier step to go back to.
  bool _back() {
    if (_onePage || _step == _Step.details) return false;
    _goTo(_Step.values[_step.index - 1]);
    return true;
  }

  BillTemplate _draft({DateTime? nextDue}) {
    final auto = _autoPay && _canAutoPay && _sourceId != null;
    return BillTemplate(
      id: widget.existing?.id,
      name: _nameCtrl.text.trim(),
      icon: _icon,
      categoryId: _tagId ?? 1,
      sourceId: auto ? _sourceId! : 0,
      amount: _isFixed ? (parseCents(_amountCtrl.text) ?? 0) : 0,
      isFixed: _isFixed,
      cadence: _cadence,
      autoPay: auto,
      payDay: auto
          ? (_cadence == BillCadence.weekly ? _weekday : _monthDay)
          : null,
      payMinute: _time.hour * 60 + _time.minute,
      nextDue: nextDue,
    );
  }

  DateTime _firstDue(BillTemplate draft) {
    final old = widget.existing;
    // Renaming a bill must not drop an occurrence that is still unpaid.
    final sameSchedule =
        old != null &&
        old.autoPay &&
        old.nextDue != null &&
        old.cadence == draft.cadence &&
        old.payDay == draft.payDay &&
        old.payMinute == draft.payMinute;
    return sameSchedule
        ? old.nextDue!
        : nextBillDate(draft, after: DateTime.now());
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_checkDetails()) {
      if (!_onePage) _goTo(_Step.details);
      return;
    }
    if (_tagId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Pick a tag.')));
      return;
    }
    setState(() => _saving = true);
    var bill = _draft();
    if (bill.autoPay) {
      bill = _draft(nextDue: _firstDue(bill));
      await ensureNotifPermission(context);
    }
    if (bill.id == null) {
      await DatabaseHelper.instance.addBillTemplate(bill);
    } else {
      await DatabaseHelper.instance.updateBillTemplate(bill);
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final last = _onePage || _step == _Step.tag;
    return PopScope(
      canPop: _onePage || _step == _Step.details,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          scrolledUnderElevation: 0,
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              if (!_back()) Navigator.pop(context);
            },
          ),
          title: Text(
            widget.existing == null ? 'New Bill' : 'Edit Bill',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          actions: [
            IconButton(
              tooltip: 'Discard and close',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              _progress(),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_onePage || _step == _Step.details)
                        KeyedSubtree(
                          key: _sectionKeys[_Step.details],
                          child: _details(),
                        ),
                      if (_onePage) const SizedBox(height: 24),
                      if (_onePage || _step == _Step.schedule)
                        KeyedSubtree(
                          key: _sectionKeys[_Step.schedule],
                          child: _schedule(),
                        ),
                      if (_onePage) const SizedBox(height: 24),
                      if (_onePage || _step == _Step.tag)
                        KeyedSubtree(
                          key: _sectionKeys[_Step.tag],
                          child: _tagPicker(),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    if (!_onePage && _step != _Step.details) ...[
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: OutlinedButton(
                            onPressed: _back,
                            child: const Text('Back'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 52,
                        child: ElevatedButton(
                          onPressed: _saving
                              ? null
                              : last
                              ? _save
                              : _next,
                          child: Text(last ? 'Save bill' : 'Next'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _isDone(_Step step) {
    if (!_onePage) return step.index <= _step.index;
    return switch (step) {
      _Step.details =>
        _nameCtrl.text.trim().isNotEmpty &&
            (!_isFixed || (parseCents(_amountCtrl.text) ?? 0) > 0),
      _Step.schedule => true,
      _Step.tag => _tagId != null,
    };
  }

  Widget _progress() {
    const labels = ['Details', 'Schedule', 'Tag'];
    return ListenableBuilder(
      listenable: Listenable.merge([_nameCtrl, _amountCtrl]),
      builder: (_, _) => FormSectionBar(
        sections: [
          for (final step in _Step.values)
            FormSection(
              labels[step.index],
              key: _sectionKeys[step]!,
              done: _isDone(step),
            ),
        ],
        current: _onePage ? null : _step.index,
        onTap: _onePage
            ? null
            : (i) {
                if (i < _step.index) _goTo(_Step.values[i]);
              },
      ),
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
  );

  Widget _details() {
    final names = suggestionsForEmoji(_icon);
    return TutorialFireOnMount(
      messageId: TutorialIds.billDialogFields,
      pendingDialogKey: 'bill',
      onExplained: () {
        _explainAutoPay = true;
        if (_onePage || _step == _Step.schedule) _showAutoPayTip();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TutorialTarget(
            id: TutorialTargetIds.billDialogName,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    EmojiPickerButton(
                      value: _icon,
                      tint: Accents.orange,
                      palette: billIconPalette,
                      onPicked: (e) => setState(() => _icon = e),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _nameCtrl,
                        focusNode: _nameFocus,
                        autofocus: widget.existing == null && !_onePage,
                        style: const TextStyle(fontSize: 17),
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        onSubmitted: (_) {
                          if (_isFixed) _amountFocus.requestFocus();
                        },
                        decoration: InputDecoration(
                          labelText: 'Name',
                          hintText: 'Rent, Electricity…',
                          errorText: _nameError,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                InlineEmojiPalette(
                  palette: billIconPalette,
                  selected: _icon,
                  tint: Accents.orange,
                  onPicked: (e) => setState(() => _icon = e),
                ),
              ],
            ),
          ),
          if (names.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 2,
              children: [
                for (final name in names)
                  ActionChip(
                    label: Text(name),
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      setState(() => _nameCtrl.text = name);
                      if (_isFixed) _amountFocus.requestFocus();
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          _heading('Amount'),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Same every time')),
              ButtonSegment(value: false, label: Text('It varies')),
            ],
            selected: {_isFixed},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => _isFixed = v.first),
          ),
          const SizedBox(height: 12),
          if (_isFixed)
            TextField(
              controller: _amountCtrl,
              focusNode: _amountFocus,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [MoneyInputFormatter()],
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Amount',
                prefixIcon: amountPrefixIcon(context),
                errorText: _amountError,
              ),
            )
          else
            const Text('Kovira asks for the amount each time you record it.'),
        ],
      ),
    );
  }

  Widget _schedule() {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('How often does it repeat?'),
        SegmentedButton<BillCadence>(
          segments: [
            for (final c in BillCadence.values)
              ButtonSegment(value: c, label: Text(billCadenceLabel(c))),
          ],
          selected: {_cadence},
          showSelectedIcon: false,
          onSelectionChanged: (v) => setState(() => _cadence = v.first),
        ),
        const SizedBox(height: 16),
        Material(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              TutorialTarget(
                id: TutorialTargetIds.billAutoPay,
                child: SwitchListTile(
                  title: const Text('Pay automatically'),
                  subtitle: Text(
                    _canAutoPay
                        ? 'Records the bill and takes it from an account on time'
                        : 'Needs a set amount and a weekly or monthly repeat',
                  ),
                  value: _autoPay && _canAutoPay,
                  onChanged: _canAutoPay
                      ? (v) => setState(() => _autoPay = v)
                      : null,
                ),
              ),
              if (_autoPay && _canAutoPay) _autoPayOptions(cs),
            ],
          ),
        ),
      ],
    );
  }

  Widget _autoPayOptions(ColorScheme cs) {
    final weekly = _cadence == BillCadence.weekly;
    final firstDue = _firstDue(_draft());
    // Any week that starts on a Monday gives the weekday names.
    String weekdayName(int d) => DateFormat.EEEE().format(DateTime(2024, 1, d));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<int>(
            key: ValueKey('account_${_sources.length}'),
            initialValue: _sourceId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Take it from'),
            items: [
              for (final s in _sources)
                DropdownMenuItem(
                  value: s.id,
                  child: Text(
                    '${s.icon} ${s.name} · ${formatMoney(s.balance)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _sourceId = v),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  key: ValueKey(weekly),
                  initialValue: weekly ? _weekday : _monthDay,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'On'),
                  items: [
                    for (var d = 1; d <= (weekly ? 7 : 31); d++)
                      DropdownMenuItem(
                        value: d,
                        child: Text(weekly ? weekdayName(d) : 'Day $d'),
                      ),
                  ],
                  onChanged: (v) =>
                      setState(() => weekly ? _weekday = v! : _monthDay = v!),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: _time,
                    );
                    if (picked != null) setState(() => _time = picked);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'At'),
                    child: Text(
                      _time.format(context),
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Next payment: ${DateFormat('EEE, d MMM yyyy').format(firstDue)} '
            'at ${_time.format(context)}. If the account does not have enough, '
            'nothing is taken and Kovira lets you know.',
            style: TextStyle(
              fontSize: 13,
              color: cs.onSurface.withValues(alpha: 0.7),
            ),
          ),
          if (!weekly && _monthDay > 28) ...[
            const SizedBox(height: 6),
            Text(
              'Shorter months use their last day.',
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tagPicker() {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Tag'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tag in _tags)
              ChoiceChip(
                showCheckmark: false,
                avatar: RawCategoryIcon(
                  icon: tag.icon,
                  color: tag.color,
                  size: 14,
                ),
                label: Text(tag.name),
                selected: tag.id == _tagId,
                selectedColor: cs.primaryContainer,
                side: BorderSide(
                  color: tag.id == _tagId ? cs.primary : cs.outline,
                  width: tag.id == _tagId ? 2 : 1,
                ),
                onSelected: (_) => setState(() => _tagId = tag.id),
              ),
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: const Text('New tag'),
              onPressed: () async {
                final id = await widget.onCreateTag();
                if (id == null) return;
                _tagId = id;
                await _load();
              },
            ),
          ],
        ),
      ],
    );
  }
}
