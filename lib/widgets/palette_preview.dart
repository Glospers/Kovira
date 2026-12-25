import 'package:flutter/material.dart';

import '../theme/palettes.dart';

/// A tiny ledger page drawn in the theme's own colours.
class PalettePreview extends StatelessWidget {
  final PaletteShades shades;
  const PalettePreview(this.shades, {super.key});

  @override
  Widget build(BuildContext context) {
    Widget row(Color dot, String name, String amount, Color amountColor) =>
        Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: shades.raised,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: shades.text),
                ),
              ),
              Text(
                amount,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: amountColor,
                ),
              ),
            ],
          ),
        );

    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: shades.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: shades.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              shades.isDark ? 'Dark' : 'Light',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: shades.muted,
              ),
            ),
            row(shades.blue, 'Salary', '+900', shades.green),
            row(shades.orange, 'Food', '-24', shades.red),
            Container(
              margin: const EdgeInsets.only(top: 8),
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: shades.primary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.add, size: 16, color: shades.onPrimary),
            ),
          ],
        ),
      ),
    );
  }
}
