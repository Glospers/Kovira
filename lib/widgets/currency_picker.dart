import 'package:flutter/material.dart';

import '../app.dart';
import '../data/settings_service.dart';
import '../utils/currency_symbol.dart';

/// Lets the user pick a currency symbol, or go back to the detected one.
Future<void> showCurrencyPicker(BuildContext context) async {
  final cs = Theme.of(context).colorScheme;
  final auto = autoDetectedCurrencySymbol();
  final searchCtrl = TextEditingController();
  final entries = targetMarketSymbols.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final query = searchCtrl.text.trim().toUpperCase();
        final filtered = query.isEmpty
            ? entries
            : entries
                  .where(
                    (e) =>
                        e.key.contains(query) ||
                        e.value.toUpperCase().contains(query),
                  )
                  .toList();
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 18,
            bottom: 20 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.7,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Currency',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () async {
                        await SettingsService.instance.setCurrencyOverride(
                          null,
                        );
                        currencySymbolNotifier.value++;
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.auto_awesome, size: 18),
                      label: Text('Use auto ($auto)'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: searchCtrl,
                  onChanged: (_) => setSheet(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search by country code or symbol',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final e = filtered[i];
                      final selected =
                          SettingsService.instance.currencyOverride == e.value;
                      return ListTile(
                        dense: true,
                        leading: SizedBox(
                          width: 38,
                          child: Center(
                            child: Text(
                              e.value,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: cs.primary,
                              ),
                            ),
                          ),
                        ),
                        title: Text(
                          e.key,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        trailing: selected
                            ? Icon(Icons.check, color: cs.primary)
                            : null,
                        onTap: () async {
                          await SettingsService.instance.setCurrencyOverride(
                            e.value,
                          );
                          currencySymbolNotifier.value++;
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
