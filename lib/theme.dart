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
  static const bg = Color(0xFFFAFAFA); // final design: off-white
  static const card = Colors.white;
  static const line = Color(0xFFDDDDDD);
  static const text = Color(0xFF1E2118);
  static const muted = Color(0xFF4A4B42); // darker grey: readable outdoors

  // Feature card tints (soil / crop / fertilizer / irrigation), built from the palette
  static const soilBg = Color(0xFFF2E6DB);
  static const soilFg = Color(0xFF8B5A2B);
  static const cropBg = Color(0xFFE2ECD3);
  static const cropFg = Color(0xFF4F7F22);
  static const fertBg = Color(0xFFF8EBD0);
  static const fertFg = Color(0xFFB97B1E);
  static const irrBg = Color(0xFFD9E8F1);
  static const irrFg = Color(0xFF2A7BA9);
  static const lime = Color(0xFF86A800); // season progress bar
}

/// Traffic-light tones used for chips, scales and rings.
enum Tone { good, ok, warn, bad, neutral }

extension ToneColors on Tone {
  Color get fg => switch (this) {
    Tone.good => const Color(0xFF2F4B1B),
    Tone.ok => const Color(0xFF5D4A00),
    Tone.warn => const Color(0xFF8A4A0F),
    Tone.bad => const Color(0xFF7C2A12),
    Tone.neutral => const Color(0xFF5F5F5F),
  };
  Color get bg => switch (this) {
    Tone.good => const Color(0xFFDDE8CF),
    Tone.ok => const Color(0xFFF7E7AE),
    Tone.warn => const Color(0xFFF9E0BF),
    Tone.bad => const Color(0xFFF5D8CC),
    Tone.neutral => const Color(0xFFEAEAEA),
  };
}

TextStyle displayStyle(bool ar, {Color color = C.olive, double size = 40}) => ar
    ? GoogleFonts.cairo(fontSize: size * 0.9, fontWeight: FontWeight.w800, color: color, height: 1.15)
    : GoogleFonts.poppins(fontSize: size * 0.85, fontWeight: FontWeight.w600, color: color, height: 1.1);

/// Bold style for card titles, buttons and labels (Poppins for English, Cairo for Arabic, as on the live app).
/// Sizes were set for a condensed face, so Poppins is drawn a little smaller.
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
  const underline = BorderSide(color: Color(0xFFBDBDBD), width: 2);
  return base.copyWith(
    textTheme: textTheme,
    inputDecorationTheme: InputDecorationTheme(
      filled: false,
      contentPadding: const EdgeInsets.symmetric(vertical: 14),
      border: const UnderlineInputBorder(borderSide: underline),
      enabledBorder: const UnderlineInputBorder(borderSide: underline),
      focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: C.olive, width: 2)),
      errorBorder: UnderlineInputBorder(borderSide: BorderSide(color: Tone.bad.fg, width: 2)),
      labelStyle: headStyle(ar, color: const Color(0xFF5A5A5A), size: 19),
      floatingLabelStyle: headStyle(ar, color: C.olive, size: 17),
      hintStyle: const TextStyle(color: Color(0xFF6A6A6A)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.olive,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: headStyle(ar, size: 22, color: Colors.white),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.olive,
        minimumSize: const Size.fromHeight(52),
        side: const BorderSide(color: C.olive, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: headStyle(ar, size: 20),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: C.olive)),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.olive : null),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.olive : null),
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
      backgroundColor: C.bg,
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
