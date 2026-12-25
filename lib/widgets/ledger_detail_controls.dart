import 'package:flutter/material.dart';
import '../theme/accents.dart';

import '../models/record_sort.dart';

enum LedgerEntryAction { edit, delete }

Future<LedgerEntryAction?> showLedgerEntryActions(BuildContext context) {
  return showModalBottomSheet<LedgerEntryAction>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.edit, size: 24),
            title: const Text('Edit', style: TextStyle(fontSize: 17)),
            onTap: () => Navigator.pop(sheetContext, LedgerEntryAction.edit),
          ),
          ListTile(
            leading: Icon(Icons.delete, color: Accents.red, size: 24),
            title: const Text('Delete', style: TextStyle(fontSize: 17)),
            onTap: () => Navigator.pop(sheetContext, LedgerEntryAction.delete),
          ),
        ],
      ),
    ),
  );
}

class LedgerDetailSortControls extends StatelessWidget {
  final RecordSort sort;
  final ValueChanged<RecordSort> onChanged;

  const LedgerDetailSortControls({
    super.key,
    required this.sort,
    required this.onChanged,
  });

  Widget _sortChip(
    String label,
    RecordSort descending,
    RecordSort ascending,
    ColorScheme colors,
  ) {
    final active = sort == descending || sort == ascending;
    final isAscending = sort == ascending;
    final foreground = active ? Accents.onAccent : colors.onSurface;
    final background = active
        ? (isAscending ? Accents.teal.shade600 : Accents.deepOrange.shade600)
        : colors.surfaceContainerHighest;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: GestureDetector(
        onTap: () => onChanged(sort == descending ? ascending : descending),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
              const SizedBox(width: 3),
              Icon(
                active
                    ? (isAscending ? Icons.arrow_upward : Icons.arrow_downward)
                    : Icons.unfold_more,
                size: 11,
                color: active ? foreground : foreground.withValues(alpha: 0.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _sortChip('Date', RecordSort.dateDesc, RecordSort.dateAsc, colors),
        _sortChip(
          'Amount',
          RecordSort.amountDesc,
          RecordSort.amountAsc,
          colors,
        ),
      ],
    );
  }
}
