// ZORA theme adapter for RGB Element.
//
// Maps the generated tokens in studio_tokens.dart onto Material 3 so feature
// code consumes semantic roles (`context.zora`, `Theme.of(context)`) instead of
// raw colors. Regenerate studio_tokens.dart from docs/design/tokens.json; edit
// this file only to change how roles map onto widgets.
import 'package:material_ui/material_ui.dart';

import 'studio_tokens.dart';

export 'studio_tokens.dart';

/// Supplemental ZORA roles that Material's ColorScheme has no slot for.
@immutable
class ZoraColors extends ThemeExtension<ZoraColors> {
  const ZoraColors(this.roles);
  final StudioColorRoles roles;

  @override
  ZoraColors copyWith({StudioColorRoles? roles}) =>
      ZoraColors(roles ?? this.roles);

  // Theme switches are discrete; no interpolation between palettes.
  @override
  ZoraColors lerp(ZoraColors? other, double t) =>
      t < .5 || other == null ? this : other;
}

extension ZoraContext on BuildContext {
  StudioColorRoles get zora =>
      Theme.of(this).extension<ZoraColors>()?.roles ?? StudioPalette.light;
}

/// Text styles built from the ZORA type scale. Manrope for display and
/// headings, Inter for everything a person reads or operates.
abstract final class ZoraText {
  static TextStyle _role(
    ({double size, double height, int weight, bool display}) r, {
    FontWeight? weight,
  }) => TextStyle(
    fontFamily: r.display ? StudioFonts.display : StudioFonts.body,
    fontFamilyFallback: StudioFonts.fallback,
    fontSize: r.size,
    height: r.height,
    fontWeight: weight ?? FontWeight.values[(r.weight ~/ 100) - 1],
  );

  /// Mobile display: 32/40.
  static final display = _role(
    StudioType.display,
    weight: FontWeight.w800,
  ).copyWith(fontSize: 32, height: 1.25, letterSpacing: -1);
  static final h1 = _role(
    StudioType.h1,
    weight: FontWeight.w800,
  ).copyWith(letterSpacing: -.8);
  static final h2 = _role(StudioType.h2);
  static final h3 = _role(StudioType.h3).copyWith(letterSpacing: -.3);
  static final title = _role(StudioType.title);
  static final body = _role(StudioType.body);
  static final secondary = _role(StudioType.secondary);
  static final label = _role(StudioType.label);

  /// Tabular figures for comparable values such as percentages and dBm.
  static const tabular = [FontFeature.tabularFigures()];
}

abstract final class ZoraTheme {
  static ThemeData light() => _build(StudioPalette.light, Brightness.light);
  static ThemeData dark() => _build(StudioPalette.dark, Brightness.dark);

  static ThemeData _build(StudioColorRoles c, Brightness brightness) {
    // Explicit scheme: no seed, so nothing tints the UI away from grayscale.
    final scheme = ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.surfaceStrong,
      onPrimaryContainer: c.text,
      secondary: c.textSecondary,
      onSecondary: c.onPrimary,
      secondaryContainer: c.surfaceStrong,
      onSecondaryContainer: c.text,
      tertiary: c.textSecondary,
      onTertiary: c.onPrimary,
      tertiaryContainer: c.surfaceSubtle,
      onTertiaryContainer: c.text,
      error: c.negativeText,
      onError: c.onPrimary,
      errorContainer: c.negativeSoft,
      onErrorContainer: c.negativeText,
      surface: c.canvas,
      onSurface: c.text,
      onSurfaceVariant: c.textSecondary,
      surfaceDim: c.canvas,
      surfaceBright: c.surfaceRaised,
      surfaceContainerLowest: c.canvas,
      surfaceContainerLow: c.surface,
      surfaceContainer: c.surfaceRaised,
      surfaceContainerHigh: c.surfaceSubtle,
      surfaceContainerHighest: c.surfaceStrong,
      outline: c.borderStrong,
      outlineVariant: c.borderSubtle,
      shadow: const Color(0xFF000000),
      scrim: c.scrim,
      inverseSurface: c.primary,
      onInverseSurface: c.onPrimary,
      inversePrimary: c.onPrimary,
      surfaceTint: const Color(0x00000000),
    );

    TextStyle ink(TextStyle s, [Color? color]) =>
        s.copyWith(color: color ?? c.text);
    final textTheme = TextTheme(
      displayLarge: ink(ZoraText.display),
      displayMedium: ink(ZoraText.display),
      displaySmall: ink(ZoraText.h1),
      headlineLarge: ink(ZoraText.h1),
      headlineMedium: ink(ZoraText.h2),
      headlineSmall: ink(ZoraText.h3),
      titleLarge: ink(ZoraText.h3),
      titleMedium: ink(ZoraText.title),
      titleSmall: ink(ZoraText.secondary.copyWith(fontWeight: FontWeight.w600)),
      bodyLarge: ink(ZoraText.body),
      bodyMedium: ink(ZoraText.secondary),
      bodySmall: ink(
        ZoraText.label.copyWith(fontWeight: FontWeight.w400),
        c.textSecondary,
      ),
      labelLarge: ink(ZoraText.secondary.copyWith(fontWeight: FontWeight.w600)),
      labelMedium: ink(ZoraText.label),
      labelSmall: ink(ZoraText.label),
    );

    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.control),
    );
    final focusSide = BorderSide(color: c.focus, width: StudioLayout.focusRing);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      extensions: [ZoraColors(c)],
      fontFamily: StudioFonts.body,
      fontFamilyFallback: StudioFonts.fallback,
      textTheme: textTheme,
      scaffoldBackgroundColor: c.canvas,
      canvasColor: c.canvas,
      dividerColor: c.borderSubtle,
      focusColor: c.selection,
      hoverColor: c.selection,
      highlightColor: c.selection,
      splashColor: c.selection,
      dividerTheme: DividerThemeData(color: c.borderSubtle, thickness: 1),
      iconTheme: IconThemeData(color: c.text),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.text,
        selectionColor: c.selection,
        selectionHandleColor: c.text,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style:
            FilledButton.styleFrom(
              backgroundColor: c.primary,
              foregroundColor: c.onPrimary,
              disabledBackgroundColor: c.surfaceStrong,
              disabledForegroundColor: c.textDisabled,
              minimumSize: const Size(64, StudioLayout.touchTarget),
              shape: controlShape,
              textStyle: ZoraText.secondary.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.focused)
                    ? BorderSide(
                        color: c.onPrimary,
                        width: StudioLayout.focusRing,
                      )
                    : null,
              ),
            ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.text,
          minimumSize: const Size(64, StudioLayout.touchTarget),
          shape: controlShape,
          side: BorderSide(color: c.borderStrong),
          textStyle: ZoraText.secondary.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style:
            TextButton.styleFrom(
              foregroundColor: c.text,
              minimumSize: const Size(48, StudioLayout.touchTarget),
              shape: controlShape,
              textStyle: ZoraText.secondary.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.focused) ? focusSide : null,
              ),
            ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: c.text,
          minimumSize: const Size.square(StudioLayout.touchTarget),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        hintStyle: ZoraText.body.copyWith(color: c.textMuted),
        labelStyle: ZoraText.secondary.copyWith(color: c.textSecondary),
        prefixIconColor: c.textSecondary,
        suffixIconColor: c.textSecondary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.control),
          borderSide: BorderSide(color: c.borderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.control),
          borderSide: BorderSide(color: c.borderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.control),
          borderSide: focusSide,
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.control),
          borderSide: BorderSide(color: c.negativeText, width: 2),
        ),
        counterStyle: ZoraText.label.copyWith(color: c.textSecondary),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surface,
        selectedColor: c.primary,
        disabledColor: c.surfaceSubtle,
        checkmarkColor: c.onPrimary,
        labelStyle: ZoraText.secondary.copyWith(
          fontWeight: FontWeight.w600,
          color: c.text,
        ),
        secondaryLabelStyle: ZoraText.secondary.copyWith(
          fontWeight: FontWeight.w600,
          color: c.onPrimary,
        ),
        side: WidgetStateBorderSide.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? BorderSide(color: c.primary)
              : BorderSide(color: c.borderStrong),
        ),
        shape: const StadiumBorder(),
        showCheckmark: true,
        padding: const EdgeInsets.symmetric(horizontal: Space.s8),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.selected) ? c.onPrimary : c.borderStrong,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.primary : c.surfaceSubtle,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.primary : c.borderStrong,
        ),
        thumbIcon: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? Icon(Icons.check_rounded, size: 16, color: c.primary)
              : null,
        ),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        activeTrackColor: c.primary,
        inactiveTrackColor: c.surfaceStrong,
        thumbColor: c.primary,
        overlayColor: c.selection,
        valueIndicatorColor: c.primary,
        valueIndicatorTextStyle: ZoraText.label.copyWith(color: c.onPrimary),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.text,
        linearTrackColor: c.surfaceStrong,
        circularTrackColor: Colors.transparent,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: c.text,
        textColor: c.text,
        titleTextStyle: ZoraText.secondary.copyWith(
          fontWeight: FontWeight.w600,
          color: c.text,
        ),
        subtitleTextStyle: ZoraText.label.copyWith(
          fontWeight: FontWeight.w400,
          color: c.textSecondary,
        ),
        minVerticalPadding: Space.s12,
      ),
      expansionTileTheme: ExpansionTileThemeData(
        iconColor: c.text,
        collapsedIconColor: c.textSecondary,
        textColor: c.text,
        collapsedTextColor: c.text,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: c.primary,
        indicatorShape: const StadiumBorder(),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected)
                ? c.onPrimary
                : c.textSecondary,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => ZoraText.label.copyWith(
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? c.text : c.textSecondary,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.sheet),
        ),
        titleTextStyle: ZoraText.h3.copyWith(color: c.text),
        contentTextStyle: ZoraText.body.copyWith(color: c.textSecondary),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        textStyle: ZoraText.secondary.copyWith(color: c.text),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.control),
          side: BorderSide(color: c.borderSubtle),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.primary,
        contentTextStyle: ZoraText.secondary.copyWith(color: c.onPrimary),
        actionTextColor: c.onPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.control),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(),
    );
  }
}
