import 'package:flutter/material.dart';

import 'visuals.dart';

// Keep stored color IDs stable for existing notes and cloud rules.
const noteCardCornerRadius = 14.0;

const accents = <String, Color>{
  'violet': Color(0xffbba5ff),
  'cyan': Color(0xff63ded6),
  'pink': Color(0xfff3a0cf),
  'amber': Color(0xfff2c77d),
  'blue': Color(0xff91b7ff),
  'mint': Color(0xffa4d8b4),
  'peach': Color(0xffffb997),
  'coral': Color(0xffef999f),
  'slate': Color(0xffb7c2d7),
};
const accentNames = <String, String>{
  'violet': 'Violet',
  'cyan': 'Cyan',
  'pink': 'Pink',
  'amber': 'Amber',
  'blue': 'Blue',
  'mint': 'Mint',
  'peach': 'Peach',
  'coral': 'Coral',
  'slate': 'Slate',
};
const noteInk = Color(0xff242329);

/// Carries the chosen dark canvas through note-specific themes and Hero flights.
class NexaAppearance extends ThemeExtension<NexaAppearance> {
  final bool amoled;
  final String accent;
  const NexaAppearance({this.amoled = false, this.accent = 'violet'});
  @override
  NexaAppearance copyWith({bool? amoled, String? accent}) => NexaAppearance(
    amoled: amoled ?? this.amoled,
    accent: accent ?? this.accent,
  );
  @override
  NexaAppearance lerp(covariant NexaAppearance? other, double t) =>
      t < .5 ? this : other ?? this;
}

String appAccentOf(BuildContext context) =>
    Theme.of(context).extension<NexaAppearance>()?.accent ?? 'violet';

String _knownAccent(String accent) =>
    accents.containsKey(accent) ? accent : 'violet';

Color noteAccentOf(String color) => accents[_knownAccent(color)]!;

bool isAmoledTheme(BuildContext context) =>
    Theme.of(context).extension<NexaAppearance>()?.amoled ?? false;

// Shared surface roles are explicit, including modal/code layers that otherwise
// fall back to Material's neutral grey. The stored accent palette stays stable.
ThemeData _themeFor(
  ColorScheme scheme, {
  required String accent,
  bool amoled = false,
}) {
  final text =
      TextTheme(
        headlineMedium: const TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w600,
          height: 1.2,
          letterSpacing: -.7,
        ),
        titleLarge: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          height: 1.25,
          letterSpacing: -.5,
        ),
        titleMedium: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
        titleSmall: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
        bodyLarge: const TextStyle(fontSize: 16, height: 1.5),
        bodyMedium: const TextStyle(fontSize: 14, height: 1.5),
        bodySmall: const TextStyle(fontSize: 12, height: 1.45),
        labelLarge: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
        labelMedium: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          height: 1.3,
        ),
        labelSmall: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          height: 1.3,
        ),
      ).apply(
        fontFamily: 'SpaceGrotesk',
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
      );
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(NexaUi.blockRadius),
  );
  final buttons = TextButton.styleFrom(
    minimumSize: const Size(NexaUi.controlSize, NexaUi.controlSize),
    shape: const StadiumBorder(),
    textStyle: text.labelLarge,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: scheme.brightness,
    extensions: [NexaAppearance(amoled: amoled, accent: accent)],
    colorScheme: scheme,
    fontFamily: 'SpaceGrotesk',
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      actionsIconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 20),
    ),
    // Plain title/body fields must stay unboxed. Dialog inputs opt into a fill.
    inputDecorationTheme: const InputDecorationTheme(border: InputBorder.none),
    iconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 20),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: const CircleBorder(),
        disabledForegroundColor: scheme.onSurface.withValues(alpha: .32),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(NexaUi.controlSize, NexaUi.controlSize),
        shape: const StadiumBorder(),
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(NexaUi.controlSize, NexaUi.controlSize),
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant),
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: buttons),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      showCheckmark: false,
      side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .65)),
      color: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.primary.withValues(alpha: .16)
            : scheme.surfaceContainerLow,
      ),
      labelStyle: text.labelMedium,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primary.withValues(alpha: .16),
      labelTextStyle: WidgetStatePropertyAll(text.labelSmall),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      modalBackgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      modalElevation: 0,
      elevation: 0,
      modalBarrierColor: scheme.scrim.withValues(alpha: .55),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(NexaUi.sheetRadius),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      dragHandleSize: const Size(32, 4),
      dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: .4),
      constraints: const BoxConstraints(maxWidth: 640),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NexaUi.panelRadius),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .45)),
      ),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyMedium,
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainer,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      shadowColor: scheme.scrim.withValues(alpha: .14),
      shape: rounded,
      menuPadding: const EdgeInsets.all(8),
      textStyle: text.bodyMedium,
      iconSize: 20,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      textColor: scheme.onSurface,
      titleTextStyle: text.titleMedium,
      subtitleTextStyle: text.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
      minLeadingWidth: 24,
      horizontalTitleGap: 12,
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant.withValues(alpha: .45),
      thickness: 1,
      space: 24,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.surfaceContainerHigh,
      contentTextStyle: text.bodyMedium,
      actionTextColor: scheme.primary,
      closeIconColor: scheme.onSurfaceVariant,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NexaUi.blockRadius),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .5)),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: scheme.inverseSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      textStyle: text.bodySmall?.copyWith(color: scheme.onInverseSurface),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      extendedTextStyle: text.labelLarge,
      shape: NexaUi.noteActionShape,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: scheme.primary,
      selectionColor: scheme.primary.withValues(alpha: .28),
      selectionHandleColor: scheme.primary,
    ),
  );
}

final _baseThemes = <(Brightness, bool, String), ThemeData>{};
final _paperThemes = <(String, Brightness, bool, String), ThemeData>{};

ThemeData nexaTheme(
  Brightness brightness, {
  bool amoled = false,
  String accent = 'violet',
}) {
  final key = _knownAccent(accent);
  return _baseThemes.putIfAbsent((
    brightness,
    amoled && brightness == Brightness.dark,
    key,
  ), () => _buildNexaTheme(brightness, amoled: amoled, accent: key));
}

ThemeData _buildNexaTheme(
  Brightness brightness, {
  required String accent,
  bool amoled = false,
}) {
  final dark = brightness == Brightness.dark;
  amoled = amoled && dark;
  final surface = dark ? const Color(0xff131316) : const Color(0xfff8f7f4);
  final container = dark ? const Color(0xff222227) : const Color(0xffefede8);
  final high = dark ? const Color(0xff2c2b32) : const Color(0xffe8e5df);
  final ink = dark ? const Color(0xfff2eff3) : noteInk;
  final tint = accents[accent]!;
  Color toned(Color surface, [double strength = .025]) =>
      Color.lerp(surface, tint, strength)!;
  var scheme = ColorScheme.fromSeed(seedColor: tint, brightness: brightness)
      .copyWith(
        surface: toned(surface, dark ? .016 : .02),
        surfaceContainerLowest: toned(
          dark ? const Color(0xff0f0f12) : Colors.white,
          .014,
        ),
        surfaceContainerLow: toned(
          dark ? const Color(0xff1b1b20) : const Color(0xfffdfcf9),
          .032,
        ),
        surfaceContainer: toned(container, .045),
        surfaceContainerHigh: toned(high, .05),
        surfaceContainerHighest: toned(
          dark ? const Color(0xff35343b) : const Color(0xffe1ded8),
          .05,
        ),
        primary: dark
            ? tint
            : accent == 'violet'
            ? const Color(0xff5b4595)
            : Color.lerp(tint, noteInk, .62),
        onPrimary: dark ? const Color(0xff201b32) : Colors.white,
        onSurface: ink,
        onSurfaceVariant: dark
            ? const Color(0xffc2bdc7)
            : const Color(0xff625d67),
        secondaryContainer: toned(high, .08),
        onSecondaryContainer: ink,
        outlineVariant: dark
            ? const Color(0xff3b3942)
            : const Color(0xffdcd8d1),
        inverseSurface: dark
            ? const Color(0xffebe7f7)
            : const Color(0xff292638),
        onInverseSurface: dark ? noteInk : const Color(0xfff2effa),
      );
  if (amoled) {
    scheme = scheme.copyWith(
      surface: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: toned(const Color(0xff0a0a0e), .025),
      surfaceContainer: toned(const Color(0xff111115), .032),
      surfaceContainerHigh: toned(const Color(0xff1b1b22), .045),
      surfaceContainerHighest: toned(const Color(0xff25252d), .045),
      secondaryContainer: toned(const Color(0xff1b1b22), .065),
    );
  }
  return _themeFor(scheme, amoled: amoled, accent: accent);
}

/// Component themes are rebuilt with the note's scheme as well, so menus,
/// dialogs and tonal buttons inherit its accent instead of base-violet greys.
ThemeData notePaperTheme(
  String color, {
  required Brightness brightness,
  bool amoled = false,
  String appAccent = 'violet',
}) {
  final selected = _knownAccent(appAccent);
  final paper = _knownAccent(color);
  return _paperThemes.putIfAbsent(
    (paper, brightness, amoled && brightness == Brightness.dark, selected),
    () => _buildPaperTheme(
      paper,
      brightness: brightness,
      amoled: amoled,
      appAccent: selected,
    ),
  );
}

ThemeData _buildPaperTheme(
  String color, {
  required Brightness brightness,
  required String appAccent,
  bool amoled = false,
}) {
  amoled = amoled && brightness == Brightness.dark;
  final base = nexaTheme(brightness, amoled: amoled, accent: color).colorScheme;
  final dark = brightness == Brightness.dark;
  final accent = accents[color] ?? accents['violet']!;
  Color tint(Color layer) => amoled && layer == Colors.black
      ? Colors.black
      : Color.lerp(layer, accent, dark ? .020 : .025)!;
  final high = Color.lerp(
    base.surfaceContainerHigh,
    accent,
    dark ? .065 : .08,
  )!;
  return _themeFor(
    base.copyWith(
      surface: tint(base.surface),
      surfaceContainerLowest: tint(base.surfaceContainerLowest),
      surfaceContainerLow: tint(base.surfaceContainerLow),
      surfaceContainer: Color.lerp(
        base.surfaceContainer,
        accent,
        dark ? .045 : .07,
      ),
      surfaceContainerHigh: high,
      surfaceContainerHighest: tint(base.surfaceContainerHighest),
      primary: dark ? accent : Color.lerp(accent, noteInk, .55),
      onPrimary: dark ? noteInk : Colors.white,
      secondaryContainer: high,
      onSecondaryContainer: base.onSurface,
    ),
    amoled: amoled,
    accent: appAccent,
  );
}
