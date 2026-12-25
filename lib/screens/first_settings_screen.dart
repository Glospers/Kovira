import 'package:flutter/material.dart';

import '../app.dart';
import '../data/settings_service.dart';
import '../theme/palettes.dart';
import '../utils/currency_symbol.dart';
import '../utils/money_input.dart';
import '../widgets/bottom_bar_picker.dart';
import '../widgets/choice_button.dart';
import '../widgets/currency_picker.dart';
import '../widgets/entry_style_picker.dart';
import '../widgets/palette_preview.dart';
import 'backup_screen.dart';

/// The settings a new user is most likely to want before starting.
/// Every choice applies at once, and all of them are in Settings too.
class FirstSettingsScreen extends StatelessWidget {
  final VoidCallback onBack;
  final VoidCallback onDone;

  const FirstSettingsScreen({
    super.key,
    required this.onBack,
    required this.onDone,
  });

  Future<void> _setMode(ThemeMode mode) async {
    themeModeNotifier.value = mode;
    await SettingsService.instance.setThemeMode(mode);
  }

  Future<void> _setPalette(AppPalette palette) async {
    paletteNotifier.value = palette;
    await SettingsService.instance.setPaletteId(palette.id);
  }

  Future<void> _setEntryStyle(EntryStyle style) async {
    entryStyleNotifier.value = style;
    await SettingsService.instance.setEntryStyle(style);
  }

  Future<void> _setBottomBar(BottomBarMode mode) async {
    bottomBarModeNotifier.value = mode;
    await SettingsService.instance.setBottomBarMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: onBack),
        centerTitle: true,
        title: const Text('Make it yours', style: TextStyle(fontSize: 20)),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            themeModeNotifier,
            paletteNotifier,
            entryStyleNotifier,
            bottomBarModeNotifier,
            currencySymbolNotifier,
          ]),
          builder: (context, _) => _content(context),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final faded = TextStyle(
      fontSize: 14,
      color: cs.onSurface.withValues(alpha: 0.7),
    );
    final mode = themeModeNotifier.value;
    final style = entryStyleNotifier.value;
    final bar = bottomBarModeNotifier.value;
    final override = SettingsService.instance.currencyOverride;
    final auto = autoDetectedCurrencySymbol();
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            children: [
              Text(
                'You can change all of this later in Settings.',
                textAlign: TextAlign.center,
                style: faded,
              ),
              const SizedBox(height: 20),
              const _Heading(Icons.palette_outlined, 'Look'),
              Row(
                children: [
                  for (final (label, value) in const [
                    ('Light', ThemeMode.light),
                    ('Dark', ThemeMode.dark),
                    ('Auto', ThemeMode.system),
                  ]) ...[
                    if (value != ThemeMode.light) const SizedBox(width: 8),
                    ChoiceButton(
                      label: label,
                      selected: mode == value,
                      onTap: () => _setMode(value),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  children: [
                    for (final palette in AppPalette.all)
                      _ThemeCard(
                        palette: palette,
                        selected: palette.id == paletteNotifier.value.id,
                        onTap: () => _setPalette(palette),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              const _Heading(Icons.payments_outlined, 'Currency'),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${override ?? auto} ${formatMoney(120000)}',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => showCurrencyPicker(context),
                    child: const Text('Change'),
                  ),
                ],
              ),
              if (override == null)
                Text('Chosen from your region.', style: faded),
              const SizedBox(height: 26),
              const _Heading(Icons.touch_app_outlined, 'Bottom bar'),
              BottomBarPicker(selected: bar, onChanged: _setBottomBar),
              const SizedBox(height: 12),
              Text(
                bar == BottomBarMode.tabs
                    ? 'Every page is one tap away. Swiping works too.'
                    : 'One big button for the page you are on. Swipe to '
                          'change page.',
                style: faded,
              ),
              const SizedBox(height: 26),
              const _Heading(Icons.edit_note, 'Adding expenses and bills'),
              EntryStylePicker(selected: style, onChanged: _setEntryStyle),
              const SizedBox(height: 12),
              Text(
                style == EntryStyle.stepByStep
                    ? 'Kovira asks one question at a time.'
                    : 'Everything is on one form, to fill in any order.',
                style: faded,
              ),
              const SizedBox(height: 4),
              Text(
                'Not sure? Just pick one. You can switch both at any time in '
                'Settings, under Bottom bar and Adding expenses and bills.',
                style: faded,
              ),
              const SizedBox(height: 26),
              const _Heading(Icons.restore, 'Used Kovira before?'),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const BackupScreen()),
                ),
                icon: const Icon(Icons.download),
                label: const Text('Restore a backup'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: onDone,
            child: const Text(
              'Start using Kovira',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Heading(this.icon, this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Icon(icon, size: 24, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

class _ThemeCard extends StatelessWidget {
  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeCard({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: cs.surfaceContainerHighest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: selected ? cs.primary : Colors.transparent,
              width: 2,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              width: 156,
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  PalettePreview(dark ? palette.dark : palette.light),
                  const SizedBox(height: 8),
                  Text(
                    palette.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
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
