import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Colours from the Baidar design guide.
/// Palette: #9B5B24 brown · #DDA15B sand · #FEFAE0 cream · #90A366 sage · #475835 olive.
class C {
  static const olive = Color(0xFF475835);
  static const oliveSoft = Color(0xFF90A366); // sage
  static const brown = Color(0xFF9B5B24);
  static const sand = Color(0xFFDDA15B);
  static const cream = Color(0xFFFEFAE0);
  static const bg = cream;
  static const card = Colors.white;
  static const line = Color(0xFFE9E3CC);
  static const text = Color(0xFF2A2E22);
  static const muted = Color(0xFF6E6F62);

  // Feature card tints (soil / crop / fertilizer / irrigation), built from the palette
  static const soilBg = Color(0xFFF4E4D2);
  static const soilFg = brown;
  static const cropBg = Color(0xFFE6EDD6);
  static const cropFg = olive;
  static const fertBg = Color(0xFFF9E8CC);
  static const fertFg = Color(0xFFB0732C);
  static const irrBg = Color(0xFFDEEBEC);
  static const irrFg = Color(0xFF3C7A8C);
  static const lime = Color(0xFF86A800); // season progress bar
}

/// Traffic-light tones used for chips, scales and rings.
enum Tone { good, ok, warn, bad, neutral }

extension ToneColors on Tone {
  Color get fg => switch (this) {
    Tone.good => const Color(0xFF55762F),
    Tone.ok => const Color(0xFF9A7A1E),
    Tone.warn => const Color(0xFFBF6F22),
    Tone.bad => const Color(0xFFB4402C),
    Tone.neutral => const Color(0xFF75766A),
  };
  Color get bg => switch (this) {
    Tone.good => const Color(0xFFE3EBD1),
    Tone.ok => const Color(0xFFF5EBC6),
    Tone.warn => const Color(0xFFF8E2C4),
    Tone.bad => const Color(0xFFF5D9CF),
    Tone.neutral => const Color(0xFFECE9DA),
  };
}

TextStyle displayStyle(bool ar, {Color color = C.olive, double size = 40}) => ar
    ? GoogleFonts.cairo(fontSize: size * 0.9, fontWeight: FontWeight.w800, color: color, height: 1.15)
    : GoogleFonts.poppins(fontSize: size * 0.85, fontWeight: FontWeight.w600, color: color, height: 1.1);

/// Bold style for card titles, buttons and labels (Poppins for English, Cairo for Arabic).
TextStyle headStyle(bool ar, {Color color = C.olive, double size = 20}) => ar
    ? GoogleFonts.cairo(fontSize: size * 0.85, fontWeight: FontWeight.w700, color: color)
    : GoogleFonts.poppins(fontSize: size * 0.78, fontWeight: FontWeight.w600, color: color);

/// Applies a Google font to every style of [t] (keeps each style's weight/size).
TextTheme _fonted(TextTheme t, TextStyle Function({TextStyle? textStyle}) font) => TextTheme(
  displayLarge: font(textStyle: t.displayLarge),
  displayMedium: font(textStyle: t.displayMedium),
  displaySmall: font(textStyle: t.displaySmall),
  headlineLarge: font(textStyle: t.headlineLarge),
  headlineMedium: font(textStyle: t.headlineMedium),
  headlineSmall: font(textStyle: t.headlineSmall),
  titleLarge: font(textStyle: t.titleLarge),
  titleMedium: font(textStyle: t.titleMedium),
  titleSmall: font(textStyle: t.titleSmall),
  bodyLarge: font(textStyle: t.bodyLarge),
  bodyMedium: font(textStyle: t.bodyMedium),
  bodySmall: font(textStyle: t.bodySmall),
  labelLarge: font(textStyle: t.labelLarge),
  labelMedium: font(textStyle: t.labelMedium),
  labelSmall: font(textStyle: t.labelSmall),
);

ThemeData buildTheme(bool ar) {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: C.olive, primary: C.olive, surface: C.bg),
    scaffoldBackgroundColor: C.bg,
  );
  final textTheme = _fonted(
    base.textTheme,
    ar ? GoogleFonts.cairo : GoogleFonts.poppins,
  ).apply(bodyColor: C.text, displayColor: C.text);
  return base.copyWith(
    textTheme: textTheme,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFE4DDC3)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.olive, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Tone.bad.fg),
      ),
      labelStyle: const TextStyle(color: C.muted),
      floatingLabelStyle: const TextStyle(color: C.olive),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.olive,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.olive,
        minimumSize: const Size.fromHeight(50),
        side: const BorderSide(color: C.olive, width: 1.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: C.olive)),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.olive : null),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? C.olive : const Color(0xFFE9E5D6),
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      thumbColor: WidgetStateProperty.all(Colors.white),
      thumbIcon: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? const Icon(Icons.check_rounded, size: 16, color: C.olive)
            : const Icon(Icons.close_rounded, size: 16, color: C.muted),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: C.olive,
      foregroundColor: Colors.white,
      shape: StadiumBorder(),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: C.cream,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: C.fertBg,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      height: 64,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => textTheme.labelMedium?.copyWith(
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? C.brown : C.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? C.brown : C.muted),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    // Pages open with a smooth fade-and-rise on every platform.
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
