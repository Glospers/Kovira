import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'palettes.dart';

/// The accent colours of the theme in use.
///
/// They are static because most of the app picks colours outside a build
/// method. [PaletteScope] keeps them in step with the theme on screen.
abstract final class Accents {
  static AppPalette _palette = AppPalette.kovira;
  static Brightness _brightness = Brightness.light;
  static final _swatches = <Color, MaterialColor>{};

  /// Returns true when the colours changed.
  static bool use(AppPalette palette, Brightness brightness) {
    if (_palette.id == palette.id && _brightness == brightness) return false;
    _palette = palette;
    _brightness = brightness;
    return true;
  }

  static PaletteShades get shades => _palette.shades(_brightness);
  static bool get isKovira => _palette.isKovira;

  static MaterialColor get red => _swatch(shades.red);
  static MaterialColor get orange => _swatch(shades.orange);
  static MaterialColor get yellow => _swatch(shades.yellow);
  static MaterialColor get green => _swatch(shades.green);
  static MaterialColor get teal => _swatch(shades.teal);
  static MaterialColor get blue => _swatch(shades.blue);
  static MaterialColor get indigo => _swatch(shades.indigo);
  static MaterialColor get purple => _swatch(shades.purple);

  /// The Budget colour. Other themes have a single orange, which Bills uses.
  static MaterialColor get deepOrange {
    if (isKovira) return Colors.deepOrange;
    final base = shades.yellow;
    return shades.isDark
        ? yellow
        : _swatch(Color.lerp(base, Colors.black, 0.15)!);
  }

  static MaterialColor get grey => isKovira ? Colors.grey : _swatch(shades.muted);
  static MaterialColor get gold => isKovira ? Colors.yellow : yellow;
  static Color get learn => isKovira ? const Color(0xFFFFA000) : shades.yellow;
  static Color get expense => isKovira ? const Color(0xFFB71C1C) : shades.red;

  /// Text and icons on top of a solid accent.
  static Color get onAccent =>
      isKovira || !shades.isDark ? Colors.white : shades.background;

  /// A dark card tinted with [color]; [kovira] is the default theme's shade.
  static Color darkCard(Color color, Color kovira) =>
      isKovira ? kovira : shades.tint(color, 0.14);

  static Color darkBorder(Color color, Color kovira) =>
      isKovira ? kovira : shades.tint(color, 0.35);

  static Color get expenseBackground => isKovira
      ? (shades.isDark ? AppColorsDark.expenseBg : AppColorsLight.expenseBg)
      : (shades.isDark ? shades.tint(shades.red) : shades.red);

  static Color get expenseForeground => isKovira
      ? (shades.isDark ? AppColorsDark.expenseFg : AppColorsLight.expenseFg)
      : (shades.isDark ? shades.red : Colors.white);

  static MaterialColor _swatch(Color base) {
    if (base is MaterialColor) return base;
    return _swatches.putIfAbsent(base, () {
      Color light(double t) => Color.lerp(base, Colors.white, t)!;
      return MaterialColor(base.toARGB32(), {
        50: light(0.88),
        100: light(0.78),
        200: light(0.60),
        300: light(0.30),
        400: base,
        500: base,
        600: base,
        700: base,
        800: base,
        900: base,
      });
    });
  }
}

/// Points [Accents] at the theme on screen and redraws everything below when
/// it changes, since those colours are not inherited.
class PaletteScope extends StatefulWidget {
  final AppPalette palette;
  final Widget child;

  const PaletteScope({super.key, required this.palette, required this.child});

  @override
  State<PaletteScope> createState() => _PaletteScopeState();
}

class _PaletteScopeState extends State<PaletteScope> {
  @override
  Widget build(BuildContext context) {
    if (Accents.use(widget.palette, Theme.of(context).brightness)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _redraw(this.context as Element);
      });
    }
    return widget.child;
  }

  void _redraw(Element element) {
    element.markNeedsBuild();
    element.visitChildren(_redraw);
  }
}
