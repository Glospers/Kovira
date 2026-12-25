import 'package:flutter/material.dart';
import '../app.dart';
import '../data/settings_service.dart';

bool get usesOnePageForms => entryStyleNotifier.value == EntryStyle.onePage;

/// One part of a form, and where to scroll when its label is tapped.
class FormSection {
  final String label;
  final bool done;
  final GlobalKey key;

  const FormSection(this.label, {required this.key, this.done = true});
}

/// The labelled bars above a form.
class FormSectionBar extends StatelessWidget {
  final List<FormSection> sections;

  /// The section shown on its own, or null when all of them are on the page.
  final int? current;
  final ValueChanged<int>? onTap;

  const FormSectionBar({
    super.key,
    required this.sections,
    this.current,
    this.onTap,
  });

  void _show(int index) {
    if (onTap != null) return onTap!(index);
    final target = sections[index].key.currentContext;
    if (target == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          for (final (i, section) in sections.indexed)
            Expanded(
              child: InkWell(
                onTap: () => _show(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    children: [
                      Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: section.done
                              ? cs.primary
                              : cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        section.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: i == current
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: cs.onSurface.withValues(
                            alpha: section.done ? 1 : 0.7,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A form in a pop-up, or on a whole page when the user picked "All on one
/// page" in Settings.
class FormDialog extends StatelessWidget {
  final Widget title;
  final Widget content;
  final List<Widget> actions;
  final EdgeInsets? insetPadding;
  final List<FormSection> sections;

  const FormDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    this.insetPadding,
    this.sections = const [],
  });

  @override
  Widget build(BuildContext context) {
    if (!usesOnePageForms) {
      return AlertDialog(
        insetPadding: insetPadding,
        title: title,
        content: content,
        actions: actions,
      );
    }
    return Dialog.fullscreen(
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                  child: title,
                ),
              ),
              if (sections.length > 1) FormSectionBar(sections: sections),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: content,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    for (final (i, action) in actions.indexed) ...[
                      if (i > 0) const SizedBox(width: 12),
                      Expanded(child: SizedBox(height: 52, child: action)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
