import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum AppAppearance {
  modern('Modern dark', 'Modern dark', 'Soft green on charcoal'),
  // Existing installations stored the original cyan palette as "Dark".
  classic(
    'Dark',
    'Classic cyan',
    'Cyan on slate, with the original charging artwork',
  ),
  black('AMOLED Black', 'AMOLED Black', 'Pure black with green accents'),
  system(
    'System default',
    'System default',
    'Follow your phone’s light or dark setting',
  );

  const AppAppearance(this.setting, this.label, this.description);
  final String setting, label, description;

  static AppAppearance fromSetting(Object? raw) => values.firstWhere(
    (option) => option.setting == raw,
    orElse: () => modern,
  );

  ThemeMode get mode => this == system ? ThemeMode.system : ThemeMode.dark;
  ThemeData get dark => _darkThemes[this]!;
  ThemeData get light => _lightTheme;

  ColorScheme preview(BuildContext context) =>
      this == system &&
          MediaQuery.platformBrightnessOf(context) == Brightness.light
      ? light.colorScheme
      : dark.colorScheme;
}

final _darkThemes = {
  for (final option in AppAppearance.values)
    option: _makeTheme(option, Brightness.dark),
};
final _lightTheme = _makeTheme(AppAppearance.system, Brightness.light);

ThemeData _makeTheme(AppAppearance option, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final classic = option == AppAppearance.classic;
  final black = option == AppAppearance.black;
  final accent = classic ? const Color(0xFF35D0BD) : const Color(0xFFA8E58C);
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
      .copyWith(
        primary: dark ? accent : const Color(0xFF386327),
        onPrimary: dark ? const Color(0xFF101311) : Colors.white,
        surface: !dark
            ? const Color(0xFFF6F8F4)
            : black
            ? Colors.black
            : classic
            ? const Color(0xFF0D1117)
            : const Color(0xFF101311),
        surfaceContainer: !dark
            ? Colors.white
            : black
            ? const Color(0xFF101210)
            : classic
            ? const Color(0xFF181F27)
            : const Color(0xFF191E1B),
        surfaceContainerHigh: !dark
            ? null
            : classic
            ? const Color(0xFF222C36)
            : const Color(0xFF232A25),
        surfaceContainerHighest: !dark
            ? null
            : classic
            ? const Color(0xFF35434D)
            : const Color(0xFF3E4B42),
        onSurface: !dark
            ? null
            : classic
            ? const Color(0xFFE8EDF3)
            : const Color(0xFFF1F3ED),
        onSurfaceVariant: !dark
            ? null
            : classic
            ? const Color(0xFFA3B4C4)
            : const Color(0xFFADB8AF),
        outline: !dark
            ? null
            : classic
            ? const Color(0xFF798996)
            : const Color(0xFF727F75),
        outlineVariant: !dark
            ? null
            : classic
            ? const Color(0xFF33404B)
            : const Color(0xFF333D36),
        secondary: dark
            ? (classic ? const Color(0xFFA9BEFF) : const Color(0xFF9ECAE4))
            : const Color(0xFF275F7D),
        tertiary: dark ? const Color(0xFFF1C66D) : const Color(0xFF755600),
        error: !dark
            ? null
            : classic
            ? const Color(0xFFF58C87)
            : const Color(0xFFFFA39D),
      );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'sans-serif',
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      titleSpacing: 16,
      scrolledUnderElevation: 0,
      backgroundColor: scheme.surface,
      titleTextStyle: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w600,
        letterSpacing: -.5,
        color: scheme.onSurface,
      ),
      systemOverlayStyle:
          (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: scheme.surfaceContainer,
              ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.primary.withValues(alpha: .17),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      subtitleTextStyle: TextStyle(
        fontSize: 14,
        height: 1.4,
        color: scheme.onSurfaceVariant,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      shape: shape,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        minimumSize: const Size(48, 48),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        minimumSize: const Size(48, 48),
      ),
    ),
    dividerColor: scheme.outlineVariant,
    sliderTheme: const SliderThemeData(trackHeight: 3),
  );
}
