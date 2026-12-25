import 'package:flutter/material.dart';
import '../theme/accents.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/database_helper.dart';
import '../models/due_group.dart';
import '../models/ledger_entry.dart';
import '../models/record_sort.dart';
import '../theme/app_colors.dart';
import '../utils/money_input.dart';
import '../widgets/ledger_detail_header.dart';
import '../widgets/ledger_detail_controls.dart';
import 'add_entry_screen.dart';

class DueHistoryScreen extends StatefulWidget {
  final DueKey dueKey;
  final String name;
  final String categoryIcon;

  const DueHistoryScreen({
    super.key,
    required this.dueKey,
    required this.name,
    required this.categoryIcon,
  });

  @override
  State<DueHistoryScreen> createState() => _DueHistoryScreenState();
}

typedef _History = ({
  DueGroup group,
  List<DuePayment> payments,
  Map<int, String> sources,
});
typedef _HistoryLine = ({
  DateTime date,
  String label,
  int amount,
  LedgerEntry? entry,
});

class _DueHistoryScreenState extends State<DueHistoryScreen> {
  static const _sortKey = 'due_history_sort_mode';
  late Future<_History?> _history = _load();
  RecordSort _sort = RecordSort.dateAsc;

  @override
  void initState() {
    super.initState();
    _loadSort();
  }

  Future<void> _loadSort() async {
    final prefs = await SharedPreferences.getInstance();
    final index = prefs.getInt(_sortKey);
    if (!mounted ||
        index == null ||
        index < 0 ||
        index >= RecordSort.values.length) {
      return;
    }
    setState(() => _sort = RecordSort.values[index]);
  }

  Future<void> _setSort(RecordSort sort) async {
    setState(() => _sort = sort);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_sortKey, sort.index);
  }

  int _compareLines(_HistoryLine left, _HistoryLine right) {
    final date = left.date.compareTo(right.date);
    final amount = left.amount.compareTo(right.amount);
    final order = switch (_sort) {
      RecordSort.dateDesc => -date,
      RecordSort.dateAsc => date,
      RecordSort.amountDesc => amount == 0 ? date : -amount,
      RecordSort.amountAsc => amount == 0 ? date : amount,
    };
    return order != 0
        ? order
        : (left.entry?.id ?? 0).compareTo(right.entry?.id ?? 0);
  }

  Future<_History?> _load() async {
    final db = DatabaseHelper.instance;
    final history = await db.getDueHistory(widget.dueKey);
    if (history == null) return null;
    final sources = await db.getAllSources();
    return (
      group: history.group,
      payments: history.payments,
      sources: {
        for (final source in sources)
          if (source.id != null) source.id!: source.name,
      },
    );
  }

  Future<void> _openEntryActions(LedgerEntry entry) async {
    final action = await showLedgerEntryActions(context);
    if (!mounted || action == null) return;
    if (action == LedgerEntryAction.edit) {
      final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => AddEntryScreen(existing: entry)),
      );
      if (changed != true) return;
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(
            'Delete due entry?',
            style: TextStyle(fontSize: 20),
          ),
          content: const Text(
            'Any payments for this entry will be reversed in your accounts.',
            style: TextStyle(fontSize: 16),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Accents.red,
                foregroundColor: Accents.onAccent,
              ),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      await DatabaseHelper.instance.deleteEntry(entry.id!);
    }
    if (mounted) setState(() => _history = _load());
  }

  Widget _breakdown(_History history) {
    final group = history.group;
    final dateFormat = DateFormat('d MMM y');
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final clearedFill = DueColors.clearedFill(context);
    final clearedText = DueColors.clearedText(context);
    final byPayment = <({DateTime date, int sourceId}), int>{};
    var recordedPaid = 0;
    for (final payment in history.payments) {
      final key = (date: payment.date, sourceId: payment.sourceId);
      byPayment[key] = (byPayment[key] ?? 0) + payment.amount;
      recordedPaid += payment.amount;
    }
    final earlierPaid = group.paidAmount - recordedPaid;
    final initialId = group.entries
        .map((entry) => entry.id!)
        .reduce((first, second) => first < second ? first : second);
    final lines = <_HistoryLine>[
      for (final entry in group.entries)
        (
          date: entry.date,
          label: entry.id == initialId ? 'Initial due' : 'Added to due',
          amount: entry.amount,
          entry: entry,
        ),
      for (final payment in byPayment.entries)
        (
          date: payment.key.date,
          label: switch (history.sources[payment.key.sourceId]) {
            final String source => 'Paid from $source',
            null => 'Payment cleared',
          },
          amount: payment.value,
          entry: null,
        ),
    ]..sort(_compareLines);

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        LedgerDetailAmountHeader(
          label: 'Still owed',
          amount: group.remainingDue,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('All-time totals', style: theme.textTheme.titleSmall),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _summaryValue('Total added', group.amount)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _summaryValue('Total paid', group.paidAmount),
                  ),
                ],
              ),
              if (earlierPaid > 0) ...[
                const SizedBox(height: 10),
                Text(
                  '${formatMoney(earlierPaid)} of total paid is from earlier payments combined.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: LedgerDetailSortControls(sort: _sort, onChanged: _setSort),
          ),
        ),
        ...lines.map((line) {
          final entry = line.entry;
          final cleared = entry == null;
          return ListTile(
            tileColor: cleared ? clearedFill : null,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 4,
            ),
            leading: Text(
              cleared ? '✅' : '📝',
              style: const TextStyle(fontSize: 22),
            ),
            title: Text(line.label, style: const TextStyle(fontSize: 17)),
            subtitle: Text(
              dateFormat.format(line.date),
              style: TextStyle(
                fontSize: 13,
                color: cleared ? clearedText : Accents.grey,
              ),
            ),
            trailing: Text(
              formatMoney(line.amount),
              style: TextStyle(
                color: cleared ? clearedText : cs.error,
                fontSize: 17,
                fontWeight: FontWeight.w500,
              ),
            ),
            onTap: entry == null ? null : () => _openEntryActions(entry),
            onLongPress: entry == null ? null : () => _openEntryActions(entry),
          );
        }),
      ],
    );
  }

  Widget _summaryValue(String label, int amount) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodySmall),
        Text(formatMoney(amount), style: theme.textTheme.titleMedium),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: LedgerDetailTitle(icon: widget.categoryIcon, title: widget.name),
      ),
      body: FutureBuilder<_History?>(
        future: _history,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load due history.'));
          }
          final history = snapshot.data;
          if (history == null) {
            return const Center(child: Text('No due entries'));
          }
          return _breakdown(history);
        },
      ),
    );
  }
}
