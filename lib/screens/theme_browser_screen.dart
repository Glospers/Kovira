import 'package:flutter/material.dart';

import '../app.dart';
import '../data/settings_service.dart';
import '../theme/palettes.dart';
import '../utils/app_info.dart';

class ThemeBrowserScreen extends StatelessWidget {
  const ThemeBrowserScreen({super.key});

  Future<void> _use(AppPalette palette) async {
    paletteNotifier.value = palette;
    await SettingsService.instance.setPaletteId(palette.id);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Themes', style: TextStyle(fontSize: 20)),
      ),
      body: SafeArea(
        child: ValueListenableBuilder<AppPalette>(
          valueListenable: paletteNotifier,
          builder: (context, current, _) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Text(
                'Each theme has a light and a dark side. Which one you see '
                'follows Light, Dark or Auto in Settings.',
                style: TextStyle(color: cs.onSurface.withValues(alpha: 0.7)),
              ),
              const SizedBox(height: 16),
              for (final palette in AppPalette.all)
                _ThemeTile(
                  palette: palette,
                  selected: palette.id == current.id,
                  onTap: () => _use(palette),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () => _requestTheme(context),
                icon: const Icon(Icons.palette_outlined),
                label: const Text('Request a theme'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _requestTheme(BuildContext context) async {
    final request = await showDialog<({String name, String details})>(
      context: context,
      builder: (_) => const _RequestThemeDialog(),
    );
    if (request == null || !context.mounted) return;
    await emailStudio(
      context,
      subject: 'Kovira theme request: ${request.name}',
      body: 'Theme: ${request.name}\n\n${request.details}'.trim(),
    );
  }
}

class _ThemeTile extends StatelessWidget {
  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeTile({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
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
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          palette.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (selected) Icon(Icons.check_circle, color: cs.primary),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _Preview(palette.light)),
                      const SizedBox(width: 10),
                      Expanded(child: _Preview(palette.dark)),
                    ],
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

/// A tiny ledger page drawn in the theme's own colours.
class _Preview extends StatelessWidget {
  final PaletteShades shades;
  const _Preview(this.shades);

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

class _RequestThemeDialog extends StatefulWidget {
  const _RequestThemeDialog();

  @override
  State<_RequestThemeDialog> createState() => _RequestThemeDialogState();
}

class _RequestThemeDialogState extends State<_RequestThemeDialog> {
  final _nameCtrl = TextEditingController();
  final _detailsCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _detailsCtrl.dispose();
    super.dispose();
  }

  void _send() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Which theme would you like?');
      return;
    }
    Navigator.pop(context, (name: name, details: _detailsCtrl.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Request a theme'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _nameCtrl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: 'Theme name',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _detailsCtrl,
            textCapitalization: TextCapitalization.sentences,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Link or colours (optional)',
            ),
          ),
          const SizedBox(height: 12),
          const Text('Opens your email app with a message to $supportEmail.'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(onPressed: _send, child: const Text('Write email')),
      ],
    );
  }
}
