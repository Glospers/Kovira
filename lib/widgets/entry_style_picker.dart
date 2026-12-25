import 'package:flutter/material.dart';

import '../data/settings_service.dart';

/// Offers both entry styles, each with a small form that fills itself in.
/// Both forms record the same expense, so the difference is easy to see.
class EntryStylePicker extends StatefulWidget {
  final EntryStyle selected;
  final ValueChanged<EntryStyle> onChanged;

  const EntryStylePicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  State<EntryStylePicker> createState() => _EntryStylePickerState();
}

class _EntryStylePickerState extends State<EntryStylePicker>
    with SingleTickerProviderStateMixin {
  static const _questions = 4;

  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  )..addListener(_tick);

  int _question = 0;
  bool _answered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _clock.stop();
      _question = 2;
      _answered = true;
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  void _tick() {
    final at = _clock.value * _questions;
    final question = at.floor().clamp(0, _questions - 1);
    final answered = at - question > 0.5;
    if (question == _question && answered == _answered) return;
    setState(() {
      _question = question;
      _answered = answered;
    });
  }

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: _StyleCard(
          label: 'Step by step',
          selected: widget.selected == EntryStyle.stepByStep,
          onTap: () => widget.onChanged(EntryStyle.stepByStep),
          form: _StepForm(question: _question, answered: _answered),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: _StyleCard(
          label: 'All on one page',
          selected: widget.selected == EntryStyle.onePage,
          onTap: () => widget.onChanged(EntryStyle.onePage),
          form: _PageForm(answers: _question + (_answered ? 1 : 0)),
        ),
      ),
    ],
  );
}

class _StyleCard extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget form;

  const _StyleCard({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.form,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Semantics(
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
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                ExcludeSemantics(
                  child: MediaQuery.withNoTextScaling(
                    child: FittedBox(
                      child: Container(
                        width: 140,
                        height: 218,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: theme.scaffoldBackgroundColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: cs.outline.withValues(alpha: 0.4),
                          ),
                        ),
                        child: form,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: selected ? cs.primary : cs.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepForm extends StatelessWidget {
  final int question;
  final bool answered;
  const _StepForm({required this.question, required this.answered});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Title(),
        SizedBox(
          height: 24,
          child: Row(
            children: [
              for (final icon in const ['✅', '💵', '🍔'].take(question))
                Container(
                  width: 22,
                  height: 22,
                  margin: const EdgeInsets.only(right: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                  ),
                  child: Text(icon, style: const TextStyle(fontSize: 11)),
                ),
            ],
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Column(
              key: ValueKey(question),
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: switch (question) {
                0 => [
                  const _Question('Paid or due?'),
                  _Option('✅ Paid', chosen: answered, tall: true),
                  const SizedBox(height: 6),
                  const _Option('📝 Due / Owe', tall: true),
                ],
                1 => [
                  const _Question('Which income source?'),
                  _Option('💵 Cash', chosen: answered, tall: true),
                  const SizedBox(height: 6),
                  const _Option('🏦 Bank', tall: true),
                ],
                2 => [
                  const _Question('Which tag?'),
                  _Options(
                    const ['🍔', '🚌', '🏠'],
                    chosen: answered,
                    tall: true,
                  ),
                ],
                _ => [
                  const _Question('How much?'),
                  _Option(answered ? '24' : '', chosen: answered, tall: true),
                ],
              },
            ),
          ),
        ),
        // The last question is the only one with something to save.
        Visibility.maintain(visible: question == 3, child: const _Save()),
      ],
    );
  }
}

class _PageForm extends StatelessWidget {
  final int answers;
  const _PageForm({required this.answers});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Title(),
      const SizedBox(height: 4),
      _Options(const ['✅ Paid', '📝 Due'], chosen: answers > 0),
      const Spacer(),
      const _Question('Which income source?'),
      _Options(const ['💵 Cash', '🏦 Bank'], chosen: answers > 1),
      const Spacer(),
      const _Question('Which tag?'),
      _Options(const ['🍔', '🚌', '🏠'], chosen: answers > 2),
      const Spacer(),
      const _Question('How much?'),
      _Option(answers > 3 ? '24' : '', chosen: answers > 3),
      const Spacer(),
      const _Save(),
    ],
  );
}

class _Title extends StatelessWidget {
  const _Title();

  @override
  Widget build(BuildContext context) => const Text(
    'Add Expense',
    textAlign: TextAlign.center,
    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, height: 1.3),
  );
}

class _Question extends StatelessWidget {
  final String text;
  const _Question(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      maxLines: 1,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
    ),
  );
}

/// Answers side by side; the first one is the one that gets chosen.
class _Options extends StatelessWidget {
  final List<String> labels;
  final bool chosen;
  final bool tall;
  const _Options(this.labels, {required this.chosen, this.tall = false});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, label) in labels.indexed) ...[
        if (i > 0) const SizedBox(width: 4),
        Expanded(
          child: _Option(label, chosen: chosen && i == 0, tall: tall),
        ),
      ],
    ],
  );
}

class _Option extends StatelessWidget {
  final String label;
  final bool chosen;
  final bool tall;
  const _Option(this.label, {this.chosen = false, this.tall = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      height: tall ? 34 : 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: chosen
            ? cs.primary.withValues(alpha: 0.22)
            : cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: chosen ? cs.primary : cs.outline.withValues(alpha: 0.4),
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _Save extends StatelessWidget {
  const _Save();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: cs.primary,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'Save',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: cs.onPrimary,
        ),
      ),
    );
  }
}
