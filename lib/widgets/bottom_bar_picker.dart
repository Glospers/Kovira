import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/settings_service.dart';
import '../theme/accents.dart';
import 'main_menu_sheet.dart';
import 'main_shell.dart';
import 'preview_card.dart';

/// Offers both bottom bars, each on a small app that changes page the way
/// that bar does it: with a tap on a tab, or with a swipe.
class BottomBarPicker extends StatefulWidget {
  final BottomBarMode selected;
  final ValueChanged<BottomBarMode> onChanged;

  const BottomBarPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  State<BottomBarPicker> createState() => _BottomBarPickerState();
}

class _BottomBarPickerState extends State<BottomBarPicker>
    with SingleTickerProviderStateMixin {
  static const _visits = [3, 4, 5, 4];

  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: Duration(seconds: 2 * _visits.length),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _clock.value = 0;
    } else if (!_clock.isAnimating) {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _clock,
    builder: (context, _) {
      final at = _clock.value * _visits.length;
      final visit = at.floor() % _visits.length;
      final time = at - at.floor();
      final from = _visits[visit];
      final to = _visits[(visit + 1) % _visits.length];
      final moved = Curves.easeInOutCubic.transform(
        ((time - 0.6) / 0.35).clamp(0.0, 1.0),
      );
      final page = from + (to - from) * moved;
      // The finger shows from just before the page moves until it arrives.
      final touch = math
          .min((time - 0.4) / 0.12, (1 - time) / 0.08)
          .clamp(0.0, 1.0);

      Widget card(
        String label,
        BottomBarMode mode,
        Widget bar,
        Offset finger,
      ) => Expanded(
        child: PreviewCard(
          label: label,
          selected: widget.selected == mode,
          onTap: () => widget.onChanged(mode),
          height: 190,
          padding: EdgeInsets.zero,
          child: Stack(
            children: [
              Column(
                children: [
                  Expanded(child: _Pages(page)),
                  bar,
                ],
              ),
              Positioned(
                left: finger.dx - 9,
                top: finger.dy - 9,
                child: Opacity(opacity: touch, child: const _Finger()),
              ),
            ],
          ),
        ),
      );

      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          card(
            'Tabs',
            BottomBarMode.tabs,
            _TabsBar(page),
            Offset((to + 0.5) * _pageWidth / _pages.length, 172),
          ),
          const SizedBox(width: 10),
          card(
            'Dedicated',
            BottomBarMode.dedicated,
            _DedicatedBar(page),
            Offset(_pageWidth / 2 + (to - from) * (35 - 70 * moved), 80),
          ),
        ],
      );
    },
  );
}

/// The card draws its preview 140 wide, with a border on each side.
const _pageWidth = 138.0;

final _pages = [...MainScreen.values]
  ..sort(
    (a, b) => MainShellState.indexOf(a).compareTo(MainShellState.indexOf(b)),
  );

class _Pages extends StatelessWidget {
  final double page;
  const _Pages(this.page);

  @override
  Widget build(BuildContext context) => ClipRect(
    child: Stack(
      children: [
        for (final (index, screen) in _pages.indexed)
          if ((index - page).abs() < 1)
            Positioned(
              left: (index - page) * _pageWidth,
              top: 0,
              bottom: 0,
              width: _pageWidth,
              child: _Page(MainScreenChrome.of(screen)),
            ),
      ],
    ),
  );
}

class _Page extends StatelessWidget {
  final MainScreenChrome chrome;
  const _Page(this.chrome);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(chrome.icon, size: 12, color: chrome.color),
              const SizedBox(width: 4),
              Text(
                chrome.label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Container(
            height: 30,
            decoration: BoxDecoration(
              color: chrome.color.withValues(alpha: 0.30),
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          for (var i = 0; i < 2; i++)
            Container(
              height: 16,
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
        ],
      ),
    );
  }
}

double _strength(double page, int index) =>
    (1 - (page - index).abs()).clamp(0.0, 1.0);

class _TabsBar extends StatelessWidget {
  final double page;
  const _TabsBar(this.page);

  @override
  Widget build(BuildContext context) => Container(
    height: 34,
    color: Theme.of(context).colorScheme.surface,
    child: Row(
      children: [
        for (final (index, screen) in _pages.indexed)
          Expanded(child: _tab(screen, _strength(page, index))),
      ],
    ),
  );

  Widget _tab(MainScreen screen, double strength) {
    final chrome = MainScreenChrome.of(screen);
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        Icon(
          chrome.icon,
          size: 12,
          color: chrome.color.withValues(alpha: 1 - strength),
        ),
        Positioned(
          top: 6 - 8 * strength,
          child: Opacity(
            opacity: strength,
            child: Container(
              width: 19,
              height: 19,
              decoration: BoxDecoration(
                color: chrome.color,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.add, size: 13, color: Accents.onAccent),
            ),
          ),
        ),
      ],
    );
  }
}

class _DedicatedBar extends StatelessWidget {
  final double page;
  const _DedicatedBar(this.page);

  @override
  Widget build(BuildContext context) {
    final chrome = MainScreenChrome.of(_pages[page.round()]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final (index, screen) in _pages.indexed)
                _dot(MainScreenChrome.of(screen).color, _strength(page, index)),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: chrome.color.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(chrome.icon, size: 17, color: chrome.color),
          ),
        ],
      ),
    );
  }

  Widget _dot(Color color, double strength) => Container(
    width: 4 + 4 * strength,
    height: 4,
    margin: const EdgeInsets.symmetric(horizontal: 1.5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.4 + 0.6 * strength),
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

class _Finger extends StatelessWidget {
  const _Finger();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.25),
        border: Border.all(color: color.withValues(alpha: 0.7), width: 1.5),
      ),
    );
  }
}
