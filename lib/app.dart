import 'dart:io';

import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'data/settings_service.dart';
import 'screens/welcome_screen.dart';
import 'tutorial/tutorial_nav_observer.dart';
import 'widgets/app_bar_icon_button.dart';
import 'widgets/main_shell.dart';
import 'theme/accents.dart';
import 'theme/app_colors.dart';
import 'theme/palettes.dart';

final ValueNotifier<ThemeMode> themeModeNotifier = ValueNotifier<ThemeMode>(
  ThemeMode.system,
);

final ValueNotifier<BottomBarMode> bottomBarModeNotifier =
    ValueNotifier<BottomBarMode>(BottomBarMode.tabs);

final ValueNotifier<int> currencySymbolNotifier = ValueNotifier<int>(0);

final ValueNotifier<String> handednessNotifier = ValueNotifier<String>('right');

final ValueNotifier<EntryStyle> entryStyleNotifier = ValueNotifier<EntryStyle>(
  EntryStyle.stepByStep,
);

final ValueNotifier<AppPalette> paletteNotifier = ValueNotifier<AppPalette>(
  AppPalette.kovira,
);

class KoviraApp extends StatefulWidget {
  const KoviraApp({super.key});
  @override
  State<KoviraApp> createState() => _KoviraAppState();
}

class _KoviraAppState extends State<KoviraApp> {
  bool _welcomeSeen = true;
  bool _loaded = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onInactive: AppBarIconButton.dismissTooltips,
    );
    _loadSettings();
    _checkForAppUpdate();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  TooltipThemeData _tooltipTheme(ColorScheme colors) {
    return TooltipThemeData(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        border: Border.all(color: colors.outline.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(10),
      ),
      textStyle: TextStyle(
        color: colors.onSurface,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      margin: const EdgeInsets.symmetric(horizontal: 8),
    );
  }

  Future<void> _checkForAppUpdate() async {
    if (!Platform.isAndroid) return;
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability == UpdateAvailability.updateAvailable) {
        if (info.immediateUpdateAllowed) {
          await InAppUpdate.performImmediateUpdate();
        } else if (info.flexibleUpdateAllowed) {
          await InAppUpdate.startFlexibleUpdate();
          await InAppUpdate.completeFlexibleUpdate();
        }
      }
    } catch (_) {}
  }

  Future<void> _loadSettings() async {
    final mode = await SettingsService.instance.getThemeMode();
    final seen = await SettingsService.instance.hasSeenWelcome();
    final barMode = await SettingsService.instance.getBottomBarMode();
    final hand = await SettingsService.instance.getHandedness();
    final entryStyle = await SettingsService.instance.getEntryStyle();
    final paletteId = await SettingsService.instance.getPaletteId();
    if (mounted) {
      themeModeNotifier.value = mode;
      bottomBarModeNotifier.value = barMode;
      handednessNotifier.value = hand;
      entryStyleNotifier.value = entryStyle;
      paletteNotifier.value = AppPalette.byId(paletteId);
      setState(() {
        _welcomeSeen = seen;
        _loaded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([themeModeNotifier, paletteNotifier]),
      builder: (_, _) {
        final palette = paletteNotifier.value;
        return MaterialApp(
          title: 'Kovira',
          debugShowCheckedModeBanner: false,
          themeMode: themeModeNotifier.value,
          theme: _lightTheme(palette),
          darkTheme: _darkTheme(palette),
          navigatorObservers: [TutorialNavObserver.instance],
          builder: (_, child) => PaletteScope(palette: palette, child: child!),
          home: !_loaded
              ? const Scaffold(body: SizedBox.shrink())
              : !_welcomeSeen
              ? WelcomeScreen(
                  onDone: () => setState(() => _welcomeSeen = true),
                )
              : const MainShell(),
        );
      },
    );
  }

  ThemeData _lightTheme(AppPalette palette) {
    final p = palette.light;
    var cs = ColorScheme.fromSeed(
      seedColor: AppColorsLight.seed,
      brightness: Brightness.light,
    );

    cs = cs.copyWith(
      primary: AppColorsLight.primary,
      onPrimary: AppColorsLight.onPrimary,
      primaryContainer: AppColorsLight.primaryContainer,
      onPrimaryContainer: AppColorsLight.onPrimaryContainer,
      secondary: AppColorsLight.secondary,

      surface: AppColorsLight.cardBg,

      surfaceContainerHighest: AppColorsLight.surfaceContainerHighest,
      surfaceContainerHigh: AppColorsLight.surfaceContainerHigh,
      surfaceContainer: AppColorsLight.surfaceContainer,
      surfaceContainerLow: AppColorsLight.surfaceContainerLow,
      surfaceContainerLowest: AppColorsLight.surfaceContainerLowest,
    );
    if (!palette.isKovira) cs = _paletteScheme(p);
    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      tooltipTheme: _tooltipTheme(cs),
      scaffoldBackgroundColor: p.background,
      appBarTheme: AppBarTheme(
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      extensions: [
        palette.isKovira
            ? const KoviraColors(
                btnExpense: AppColorsLight.btnExpense,
                btnTransfer: AppColorsLight.btnTransfer,
                btnMenu: AppColorsLight.btnMenu,
              )
            : _paletteButtons(p),
      ],
      textTheme: const TextTheme(
        bodyLarge: TextStyle(fontSize: 17),
        bodyMedium: TextStyle(fontSize: 15),
        bodySmall: TextStyle(fontSize: 13),
        titleLarge: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
      ),
      cardTheme: CardThemeData(
        elevation: 2,
        color: p.surface,
        shadowColor: const Color(0x18000000),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
      ),
    );
  }

  /// A full Material scheme worked out from a palette's few colours.
  ColorScheme _paletteScheme(PaletteShades p) {
    final base = ColorScheme.fromSeed(
      seedColor: p.primary,
      brightness: p.brightness,
    );
    Color container(Color c) => p.tint(c, p.isDark ? 0.28 : 0.24);
    return base.copyWith(
      primary: p.primary,
      onPrimary: p.onPrimary,
      primaryContainer: container(p.primary),
      onPrimaryContainer: p.text,
      secondary: p.teal,
      onSecondary: p.onPrimary,
      secondaryContainer: container(p.teal),
      onSecondaryContainer: p.text,
      tertiary: p.blue,
      onTertiary: p.onPrimary,
      tertiaryContainer: container(p.blue),
      onTertiaryContainer: p.text,
      error: p.red,
      onError: p.onPrimary,
      errorContainer: container(p.red),
      onErrorContainer: p.text,
      surface: p.surface,
      onSurface: p.text,
      onSurfaceVariant: p.muted,
      surfaceContainerHighest: p.raised,
      surfaceContainerHigh: Color.lerp(p.surface, p.raised, 0.75),
      surfaceContainer: Color.lerp(p.surface, p.raised, 0.5),
      surfaceContainerLow: Color.lerp(p.surface, p.raised, 0.25),
      surfaceContainerLowest: p.surface,
      surfaceTint: Colors.transparent,
      outline: p.line,
      outlineVariant: p.line,
      inverseSurface: p.text,
      onInverseSurface: p.background,
      inversePrimary: p.primary,
    );
  }

  KoviraColors _paletteButtons(PaletteShades p) => KoviraColors(
    btnExpense: p.tint(p.red, p.isDark ? 0.18 : 0.45),
    btnTransfer: p.tint(p.blue, p.isDark ? 0.18 : 0.45),
    btnMenu: p.raised,
  );

  ThemeData _darkTheme(AppPalette palette) {
    final p = palette.dark;
    final bg = p.background;
    final surface = p.surface;
    final surface2 = p.raised;
    final onSurface = p.text;
    final onSurface2 = p.muted;
    final divider = p.line;
    final primary = p.primary;
    final onPrimary = p.onPrimary;

    const koviraScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: AppColorsDark.primary,
      onPrimary: AppColorsDark.onPrimary,
      primaryContainer: AppColorsDark.primaryContainer,
      onPrimaryContainer: AppColorsDark.onPrimaryContainer,
      secondary: AppColorsDark.secondary,
      onSecondary: AppColorsDark.onSecondary,
      secondaryContainer: AppColorsDark.secondaryContainer,
      onSecondaryContainer: AppColorsDark.onSecondaryContainer,
      tertiary: AppColorsDark.tertiary,
      onTertiary: AppColorsDark.onTertiary,
      tertiaryContainer: AppColorsDark.tertiaryContainer,
      onTertiaryContainer: AppColorsDark.onTertiaryContainer,
      error: AppColorsDark.error,
      onError: AppColorsDark.onError,
      errorContainer: AppColorsDark.errorContainer,
      onErrorContainer: AppColorsDark.onErrorContainer,
      surface: AppColorsDark.surface,
      onSurface: AppColorsDark.onSurface,
      surfaceContainerHighest: AppColorsDark.surface2,
      outline: AppColorsDark.divider,
      outlineVariant: AppColorsDark.outline2,
      shadow: Colors.black,
      inverseSurface: AppColorsDark.onSurface,
      onInverseSurface: AppColorsDark.background,
      inversePrimary: AppColorsDark.primaryDark,
    );
    final cs = palette.isKovira ? koviraScheme : _paletteScheme(p);

    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      tooltipTheme: _tooltipTheme(cs),
      scaffoldBackgroundColor: bg,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      extensions: [
        palette.isKovira
            ? const KoviraColors(
                btnExpense: AppColorsDark.btnExpense,
                btnTransfer: AppColorsDark.btnTransfer,
                btnMenu: AppColorsDark.btnMenu,
              )
            : _paletteButtons(p),
      ],
      textTheme: TextTheme(
        bodyLarge: TextStyle(fontSize: 17, color: onSurface),
        bodyMedium: TextStyle(fontSize: 15, color: onSurface),
        bodySmall: TextStyle(fontSize: 13, color: onSurface2),
        titleLarge: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: onSurface,
        ),
        titleMedium: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w500,
          color: onSurface,
        ),
        titleSmall: TextStyle(fontSize: 15, color: onSurface),
        labelLarge: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 2,
        color: surface2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: onSurface,
        elevation: 0,
        titleTextStyle: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: onSurface,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface2,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: onSurface,
        ),
        contentTextStyle: TextStyle(fontSize: 16, color: onSurface),
      ),
      listTileTheme: ListTileThemeData(
        textColor: onSurface,
        iconColor: onSurface2,
        tileColor: Colors.transparent,
      ),
      iconTheme: IconThemeData(color: onSurface2),
      dividerColor: divider,
      dividerTheme: DividerThemeData(color: divider),
      chipTheme: ChipThemeData(
        backgroundColor: surface2,
        labelStyle: TextStyle(color: onSurface, fontSize: 14),
        selectedColor: primary,
        side: BorderSide(color: divider),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface2,
        labelStyle: TextStyle(color: onSurface2, fontSize: 15),
        hintStyle: TextStyle(color: onSurface2),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: divider),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary, width: 2),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: primary),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface2,
        textStyle: TextStyle(color: onSurface, fontSize: 16),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(backgroundColor: WidgetStatePropertyAll(surface2)),
        textStyle: TextStyle(color: onSurface),
      ),
    );
  }
}

class KoviraColors extends ThemeExtension<KoviraColors> {
  final Color btnExpense;
  final Color btnTransfer;
  final Color btnMenu;

  const KoviraColors({
    required this.btnExpense,
    required this.btnTransfer,
    required this.btnMenu,
  });

  @override
  KoviraColors copyWith({
    Color? btnExpense,
    Color? btnTransfer,
    Color? btnMenu,
  }) => KoviraColors(
    btnExpense: btnExpense ?? this.btnExpense,
    btnTransfer: btnTransfer ?? this.btnTransfer,
    btnMenu: btnMenu ?? this.btnMenu,
  );

  @override
  KoviraColors lerp(KoviraColors? other, double t) {
    if (other == null) return this;
    return KoviraColors(
      btnExpense: Color.lerp(btnExpense, other.btnExpense, t)!,
      btnTransfer: Color.lerp(btnTransfer, other.btnTransfer, t)!,
      btnMenu: Color.lerp(btnMenu, other.btnMenu, t)!,
    );
  }

  static KoviraColors of(BuildContext context) =>
      Theme.of(context).extension<KoviraColors>() ??
      const KoviraColors(
        btnExpense: Color(0xFFFFCDD2),
        btnTransfer: Color(0xFFBBDEFB),
        btnMenu: Color(0xFFE0E0E0),
      );
}
