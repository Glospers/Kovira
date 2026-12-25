import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/auto_bill_service.dart';
import '../data/database_helper.dart';
import '../models/bill_template.dart';
import '../models/income_source.dart';
import '../utils/money_input.dart';

bool _sheetOpen = false;

/// Lists automatic bills that could not be paid, with a way out for each.
Future<void> showBillsNeedingAttention(BuildContext context) async {
  if (_sheetOpen) return;
  _sheetOpen = true;
  try {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _BillAttentionSheet(),
    );
  } finally {
    _sheetOpen = false;
  }
}

/// A card that stays on the page until every unpaid bill is dealt with.
class BillAttentionCard extends StatelessWidget {
  final EdgeInsetsGeometry margin;
  const BillAttentionCard({super.key, this.margin = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ValueListenableBuilder<List<BillTemplate>>(
      valueListenable: AutoBillService.instance.needsAttention,
      builder: (context, bills, _) {
        if (bills.isEmpty) return const SizedBox.shrink();
        final title = bills.length == 1
            ? '${bills.first.name} could not be paid'
            : '${bills.length} bills could not be paid';
        return Padding(
          padding: margin,
          child: Material(
            color: cs.errorContainer,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => showBillsNeedingAttention(context),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: cs.onErrorContainer),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: cs.onErrorContainer,
                            ),
                          ),
                          Text(
                            'Tap to sort it out',
                            style: TextStyle(
                              fontSize: 13,
                              color: cs.onErrorContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: cs.onErrorContainer),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BillAttentionSheet extends StatefulWidget {
  const _BillAttentionSheet();

  @override
  State<_BillAttentionSheet> createState() => _BillAttentionSheetState();
}

class _BillAttentionSheetState extends State<_BillAttentionSheet> {
  final _service = AutoBillService.instance;
  List<IncomeSource> _sources = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _service.needsAttention.addListener(_onChanged);
    _loadSources();
  }

  @override
  void dispose() {
    _service.needsAttention.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    if (_service.needsAttention.value.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    _loadSources();
  }

  Future<void> _loadSources() async {
    final sources = await DatabaseHelper.instance.getActiveSources();
    if (mounted) setState(() => _sources = sources);
  }

  Future<void> _resolve(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _service.run();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _payFrom(BillTemplate bill) async {
    final source = await showDialog<IncomeSource>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Pay ${formatMoney(bill.amount)} from'),
        children: [
          for (final s in _sources)
            SimpleDialogOption(
              onPressed: s.balance >= bill.amount
                  ? () => Navigator.pop(ctx, s)
                  : null,
              child: Opacity(
                opacity: s.balance >= bill.amount ? 1 : 0.45,
                child: Row(
                  children: [
                    Text(s.icon, style: const TextStyle(fontSize: 22)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(s.name)),
                    Text(formatMoney(s.balance)),
                  ],
                ),
              ),
            ),
          if (!_sources.any((s) => s.balance >= bill.amount))
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 8, 24, 8),
              child: Text(
                'No account has enough on its own. Add or transfer money, and '
                'Kovira will pay the bill by itself.',
              ),
            ),
        ],
      ),
    );
    if (source == null) return;
    await _resolve(
      () => DatabaseHelper.instance.payAutoBill(bill, fromSourceId: source.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bills = _service.needsAttention.value;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            const Text(
              'Bills that need you',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'These were due, but nothing was taken because the account did '
              'not have enough.',
              style: TextStyle(color: cs.onSurface.withValues(alpha: 0.7)),
            ),
            const SizedBox(height: 16),
            for (final bill in bills) _billTile(bill, cs),
          ],
        ),
      ),
    );
  }

  Widget _billTile(BillTemplate bill, ColorScheme cs) {
    final source = _sources.where((s) => s.id == bill.sourceId).firstOrNull;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(bill.icon, style: const TextStyle(fontSize: 26)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  bill.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                formatMoney(bill.amount),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Due ${DateFormat('d MMM, HH:mm').format(bill.nextDue!)} · '
            '${source == null ? 'its account was removed' : '${source.name} has ${formatMoney(source.balance)}'}',
            style: TextStyle(color: cs.onSurface.withValues(alpha: 0.7)),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _resolve(
                        () => DatabaseHelper.instance.skipAutoBill(bill),
                      ),
                child: const Text('Skip this time'),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _busy ? null : () => _payFrom(bill),
                child: const Text('Pay from…'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
