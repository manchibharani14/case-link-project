import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Monochrome tokens for Case Link: black, white and two greys only.
class AppColors {
  static const Color bg = Color(0xFFFFFFFF);
  static const Color bgSoft = Color(0xFFF5F5F5);
  static const Color panel = Color(0xFFFFFFFF);
  static const Color panelHi = Color(0xFFF5F5F5);
  static const Color border = Color(0xFF000000);
  static const Color borderLight = Color(0xFFE5E5E5);
  static const Color text = Color(0xFF000000);
  static const Color muted = Color(0xFF525252);
  static const Color faint = Color(0xFF8C8C8C);

  // Semantic names kept so the rest of the app stays unchanged.
  // The palette is strictly monochrome, so they map to black and greys.
  static const Color cyan = Color(0xFF000000);
  static const Color amber = Color(0xFF3D3D3D);
  static const Color violet = Color(0xFF3D3D3D);
  static const Color green = Color(0xFF000000);
  static const Color red = Color(0xFF000000);
  static const Color slate = Color(0xFF757575);
  static const Color pink = Color(0xFF3D3D3D);
}

/// Grey ramp used to keep networks apart without a colour accent.
const List<Color> kNetworkColors = [
  Color(0xFF000000),
  Color(0xFF3D3D3D),
  Color(0xFF757575),
  Color(0xFFA3A3A3),
  Color(0xFFC9C9C9),
];

Color networkColor(String? networkId, Map<String, dynamic> snapshot) {
  if (networkId == null) return AppColors.slate;
  final networks = (snapshot['networks'] as List?) ?? const [];
  final index = networks.indexWhere((n) => (n as Map)['id'] == networkId);
  if (index < 0) return AppColors.slate;
  return kNetworkColors[index % kNetworkColors.length];
}

Color typeColor(String? type) {
  switch (type) {
    case 'phone':
      return const Color(0xFF000000);
    case 'upi':
      return const Color(0xFF3D3D3D);
    case 'account':
      return const Color(0xFF525252);
    case 'wallet':
      return const Color(0xFF6B6B6B);
    case 'domain':
      return const Color(0xFF8C8C8C);
    case 'ip':
      return const Color(0xFFA3A3A3);
    default:
      return AppColors.slate;
  }
}

String typeShortLabel(String? type) {
  switch (type) {
    case 'phone':
      return 'Phone';
    case 'upi':
      return 'UPI';
    case 'account':
      return 'Account';
    case 'wallet':
      return 'Wallet';
    case 'domain':
      return 'Site';
    case 'ip':
      return 'IP';
    default:
      return 'ID';
  }
}

/// Mono label style for hashes, file ids and transport details.
TextStyle mono({
  double size = 12.5,
  Color color = AppColors.text,
  FontWeight weight = FontWeight.w500,
  double height = 1.35,
}) {
  return GoogleFonts.jetBrainsMono(
    fontSize: size,
    color: color,
    fontWeight: weight,
    height: height,
    letterSpacing: 0.1,
  );
}

/// Display serif used for headings and large numbers.
TextStyle display({
  double size = 40,
  Color color = AppColors.text,
  FontWeight weight = FontWeight.w700,
  double height = 1.05,
  double spacing = -0.5,
  FontStyle style = FontStyle.normal,
}) {
  return GoogleFonts.playfairDisplay(
    fontSize: size,
    color: color,
    fontWeight: weight,
    height: height,
    letterSpacing: spacing,
    fontStyle: style,
  );
}

/// Load the three families once so the first frame does not swap fonts.
void preloadFonts() {
  GoogleFonts.playfairDisplay();
  GoogleFonts.sourceSerif4();
  GoogleFonts.jetBrainsMono();
}

ThemeData buildTheme() {
  final base = ThemeData.light(useMaterial3: true);
  final body = GoogleFonts.sourceSerif4TextTheme(base.textTheme);
  final textTheme = body.copyWith(
    displayLarge: display(size: 64),
    displayMedium: display(size: 52),
    displaySmall: display(size: 44),
    headlineLarge: display(size: 36),
    headlineMedium: display(size: 30),
    headlineSmall: display(size: 24),
    titleLarge: display(size: 20, weight: FontWeight.w600),
    bodyLarge: body.bodyLarge?.copyWith(fontSize: 16, height: 1.6),
    bodyMedium: body.bodyMedium?.copyWith(fontSize: 14.5, height: 1.55),
    bodySmall: body.bodySmall?.copyWith(fontSize: 12.5, height: 1.5),
    labelLarge: GoogleFonts.jetBrainsMono(
        fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 1.1),
    labelSmall: GoogleFonts.jetBrainsMono(fontSize: 10.5, letterSpacing: 0.8),
  );
  final scheme = const ColorScheme.light(
    primary: AppColors.text,
    onPrimary: AppColors.bg,
    secondary: AppColors.text,
    onSecondary: AppColors.bg,
    surface: AppColors.panel,
    onSurface: AppColors.text,
    error: AppColors.text,
    onError: AppColors.bg,
    outline: AppColors.border,
    outlineVariant: AppColors.borderLight,
  );
  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    canvasColor: AppColors.bg,
    splashFactory: NoSplash.splashFactory,
    hoverColor: AppColors.text.withValues(alpha: 0.04),
    dividerColor: AppColors.borderLight,
    textTheme: textTheme,
    iconTheme: const IconThemeData(color: AppColors.text, size: 20),
    tooltipTheme: TooltipThemeData(
      decoration: const BoxDecoration(
        color: AppColors.text,
        borderRadius: BorderRadius.zero,
      ),
      textStyle: GoogleFonts.jetBrainsMono(
        color: AppColors.bg,
        fontSize: 11.5,
        height: 1.45,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      waitDuration: const Duration(milliseconds: 80),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: false,
      isDense: true,
      hintStyle: GoogleFonts.sourceSerif4(
          color: AppColors.muted, fontSize: 13.5, fontStyle: FontStyle.italic),
      labelStyle: const TextStyle(color: AppColors.muted, fontSize: 13.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 12),
      border: const UnderlineInputBorder(borderSide: BorderSide(color: AppColors.border, width: 2)),
      enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: AppColors.border, width: 2)),
      focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: AppColors.border, width: 4)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return AppColors.borderLight;
          return states.contains(WidgetState.hovered) ? AppColors.bg : AppColors.text;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return AppColors.muted;
          return states.contains(WidgetState.hovered) ? AppColors.text : AppColors.bg;
        }),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        side: const WidgetStatePropertyAll(BorderSide(color: AppColors.text, width: 1)),
        textStyle: const WidgetStatePropertyAll(TextStyle(
          fontFamily: 'JetBrains Mono',
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.1,
        )),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 20, vertical: 17)),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.zero)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.hovered) ? AppColors.text : Colors.transparent),
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.hovered) ? AppColors.bg : AppColors.text),
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        side: const WidgetStatePropertyAll(BorderSide(color: AppColors.text, width: 1)),
        textStyle: const WidgetStatePropertyAll(TextStyle(
          fontFamily: 'JetBrains Mono',
          fontSize: 12,
          fontWeight: FontWeight.w500,
          letterSpacing: 1.0,
        )),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.zero)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.text,
        textStyle: GoogleFonts.jetBrainsMono(
            fontWeight: FontWeight.w500, fontSize: 12, letterSpacing: 0.9),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.text,
      contentTextStyle: GoogleFonts.sourceSerif4(color: AppColors.bg, fontSize: 13.5),
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.panel,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
        side: BorderSide(color: AppColors.border),
      ),
    ),
    scrollbarTheme: const ScrollbarThemeData(
      thickness: WidgetStatePropertyAll(7),
      radius: Radius.zero,
      thumbColor: WidgetStatePropertyAll(AppColors.text),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.text,
      selectionColor: Color(0x33000000),
      selectionHandleColor: AppColors.text,
    ),
  );
}
