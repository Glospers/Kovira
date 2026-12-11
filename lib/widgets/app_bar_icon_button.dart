import 'dart:async';

import 'package:flutter/material.dart';

import 'live_icon.dart';

class AppBarIconButton extends StatelessWidget {
  static const _duration = Duration(milliseconds: 1500);
  static Timer? _tooltipExpiry;

  final Widget icon;
  final String tooltip;
  final VoidCallback onPressed;

  const AppBarIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  const AppBarIconButton.settings({super.key, required this.onPressed})
    : tooltip = 'Settings',
      icon = const SpinningIcon(
        icon: Icons.settings_outlined,
        size: 24,
        period: Duration(seconds: 18),
      );

  static void _startExpiry() {
    _tooltipExpiry?.cancel();
    _tooltipExpiry = Timer(_duration, dismissTooltips);
  }

  static void dismissTooltips() {
    _tooltipExpiry?.cancel();
    _tooltipExpiry = null;
    Tooltip.dismissAllToolTips();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => _startExpiry(),
      child: Tooltip(
        message: tooltip,
        triggerMode: TooltipTriggerMode.longPress,
        showDuration: _duration,
        onTriggered: _startExpiry,
        child: IconButton(
          icon: icon,
          onPressed: () {
            dismissTooltips();
            onPressed();
          },
        ),
      ),
    );
  }
}
