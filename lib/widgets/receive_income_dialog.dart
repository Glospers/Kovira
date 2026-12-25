import 'package:flutter/material.dart';

import '../models/income_template.dart';
import '../utils/currency_symbol.dart';
import '../utils/money_input.dart';

/// Asks how much arrived for an income whose amount varies. The note is ''
/// unless one was added; the result is null when cancelled.
Future<({int amount, String note})?> showReceiveIncomeDialog(
  BuildContext context,
  IncomeTemplate template,
) => showDialog<({int amount, String note})>(
  context: context,
  builder: (_) => _ReceiveIncomeDialog(template),
);

class _ReceiveIncomeDialog extends StatefulWidget {
  final IncomeTemplate template;
  const _ReceiveIncomeDialog(this.template);

  @override
  State<_ReceiveIncomeDialog> createState() => _ReceiveIncomeDialogState();
}

class _ReceiveIncomeDialogState extends State<_ReceiveIncomeDialog> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _noteOpen = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _receive() => Navigator.pop(context, (
    amount: parseCents(_amountCtrl.text) ?? 0,
    note: _noteCtrl.text.trim(),
  ));

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(14));
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      title: Center(
        child: Text(
          '${widget.template.icon} ${widget.template.name}',
          style: const TextStyle(fontSize: 20),
        ),
      ),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [MoneyInputFormatter()],
              autofocus: true,
              textInputAction: _noteOpen
                  ? TextInputAction.next
                  : TextInputAction.done,
              onSubmitted: (_) {
                if (!_noteOpen) _receive();
              },
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                hintText: 'Amount',
                prefixIcon: amountPrefixIcon(context, fontSize: 22),
                border: border,
              ),
            ),
            if (_noteOpen) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                minLines: 1,
                maxLines: 3,
                decoration: InputDecoration(labelText: 'Note', border: border),
              ),
            ],
          ],
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          onPressed: () => setState(() {
            _noteOpen = !_noteOpen;
            if (!_noteOpen) _noteCtrl.clear();
          }),
          child: Text(
            _noteOpen ? 'Remove note' : 'Add a note',
            style: const TextStyle(fontSize: 13),
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(width: 4),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: _receive,
              child: const Text('Receive', style: TextStyle(fontSize: 16)),
            ),
          ],
        ),
      ],
    );
  }
}
