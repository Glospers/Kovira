import 'package:flutter/material.dart';

/// A choice shown as a small drawing of what it looks like in the app.
class PreviewCard extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Drawn at 140 wide and scaled to fit the card.
  final double height;
  final EdgeInsetsGeometry padding;
  final Widget child;

  const PreviewCard({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.height,
    required this.child,
    this.padding = const EdgeInsets.all(8),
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
                        height: height,
                        padding: padding,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: theme.scaffoldBackgroundColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: cs.outline.withValues(alpha: 0.4),
                          ),
                        ),
                        child: child,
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
