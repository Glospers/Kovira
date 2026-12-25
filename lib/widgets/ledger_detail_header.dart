import 'package:flutter/material.dart';
import '../theme/accents.dart';
import '../utils/money_input.dart';

class LedgerDetailTitle extends StatelessWidget {
  final String icon;
  final String title;

  const LedgerDetailTitle({super.key, required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(icon, style: const TextStyle(fontSize: 26)),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            title,
            style: const TextStyle(fontSize: 20),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class LedgerDetailAmountHeader extends StatelessWidget {
  final String label;
  final int amount;
  final Widget? detail;

  const LedgerDetailAmountHeader({
    super.key,
    required this.label,
    required this.amount,
    this.detail,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      color: Accents.red.shade50,
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: Accents.red.shade300, fontSize: 15),
          ),
          const SizedBox(height: 6),
          Text(
            formatMoney(amount),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: Accents.red,
            ),
          ),
          if (detail case final extra?) ...[const SizedBox(height: 14), extra],
        ],
      ),
    );
  }
}
