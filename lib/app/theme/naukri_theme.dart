import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../shared/widgets/naukri_motion.dart';
import 'naukri_colors.dart';

class NaukriTheme {
  const NaukriTheme._();

  static final ThemeData light = _buildLight();

  static const List<String> _fallbackFonts = ['Roboto'];

  static TextStyle _heading({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? letterSpacing,
  }) =>
      GoogleFonts.plusJakartaSans(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        letterSpacing: letterSpacing,
      ).copyWith(fontFamilyFallback: _fallbackFonts);

  static TextStyle _body({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
  }) =>
      GoogleFonts.inter(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        height: height,
      ).copyWith(fontFamilyFallback: _fallbackFonts);

  static ThemeData _buildLight() {
    final base = ThemeData.light(useMaterial3: true);
    final textTheme = GoogleFonts.interTextTheme(base.textTheme)
        .copyWith(
          displaySmall: _heading(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: NaukriColors.navyInk,
            letterSpacing: -0.5,
          ),
          headlineSmall: _heading(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: NaukriColors.navyInk,
            letterSpacing: -0.3,
          ),
          titleLarge: _heading(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: NaukriColors.navyInk,
          ),
          titleMedium: _heading(
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
            color: NaukriColors.navyInk,
          ),
          bodyLarge: _body(
            fontSize: 15,
            fontWeight: FontWeight.w400,
            color: NaukriColors.slateText,
            height: 1.55,
          ),
          bodyMedium: _body(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: NaukriColors.slateText,
            height: 1.5,
          ),
          bodySmall: _body(
            fontSize: 13,
            fontWeight: FontWeight.w400,
            color: NaukriColors.mutedText,
          ),
          labelLarge: _heading(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: NaukriColors.navyInk,
          ),
        )
        .apply(fontFamilyFallback: _fallbackFonts);

    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: NaukriColors.primaryBlue,
      onPrimary: Colors.white,
      primaryContainer: NaukriColors.primaryBlueTint,
      onPrimaryContainer: NaukriColors.primaryBlue,
      secondary: NaukriColors.coralAccent,
      onSecondary: Colors.white,
      secondaryContainer: NaukriColors.coralTint,
      onSecondaryContainer: NaukriColors.coralAccent,
      tertiary: NaukriColors.emerald,
      onTertiary: Colors.white,
      tertiaryContainer: NaukriColors.emeraldTint,
      onTertiaryContainer: NaukriColors.emerald,
      error: NaukriColors.rose,
      onError: Colors.white,
      errorContainer: NaukriColors.roseTint,
      onErrorContainer: NaukriColors.rose,
      surface: NaukriColors.card,
      onSurface: NaukriColors.navyInk,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Color(0xFFFAFBFE),
      surfaceContainer: NaukriColors.surfaceSoft,
      surfaceContainerHigh: Color(0xFFEDF1F8),
      surfaceContainerHighest: Color(0xFFE5EAF3),
      onSurfaceVariant: NaukriColors.slateText,
      outline: NaukriColors.hairline,
      outlineVariant: Color(0xFFECEEF5),
      shadow: Color(0x14121224),
      scrim: Color(0x66121224),
      inverseSurface: NaukriColors.navyInk,
      onInverseSurface: Colors.white,
      inversePrimary: Color(0xFF9BB6FF),
    );

    return base.copyWith(
      scaffoldBackgroundColor: NaukriColors.canvas,
      colorScheme: scheme,
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: NaukriSoftPageTransitionsBuilder(),
          TargetPlatform.iOS: NaukriSoftPageTransitionsBuilder(),
          TargetPlatform.windows: NaukriSoftPageTransitionsBuilder(),
          TargetPlatform.macOS: NaukriSoftPageTransitionsBuilder(),
          TargetPlatform.linux: NaukriSoftPageTransitionsBuilder(),
        },
      ),
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: NaukriColors.card,
        foregroundColor: NaukriColors.navyInk,
        elevation: 0,
        scrolledUnderElevation: 2,
        shadowColor: const Color(0x14121224),
        surfaceTintColor: Colors.transparent,
        titleTextStyle: _heading(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: NaukriColors.navyInk,
        ),
      ),
      cardTheme: CardThemeData(
        color: NaukriColors.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: NaukriColors.hairline),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: NaukriColors.card,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: const Color(0x1F121224),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: NaukriColors.hairline),
        ),
        titleTextStyle: _heading(
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: NaukriColors.navyInk,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: NaukriColors.card,
        modalBackgroundColor: NaukriColors.card,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: Color(0xFFCBD5E1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: NaukriColors.card,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: const Color(0x1F121224),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: NaukriColors.hairline),
        ),
        textStyle: _body(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: NaukriColors.navyInk,
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(NaukriColors.card),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(8),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: NaukriColors.hairline),
            ),
          ),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: _body(fontSize: 13.5, color: NaukriColors.navyInk),
        menuStyle: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(NaukriColors.card),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(8),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: NaukriColors.hairline),
            ),
          ),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: NaukriColors.card,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: NaukriColors.primaryBlue,
        headerForegroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: NaukriColors.hairline),
        ),
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return NaukriColors.primaryBlue;
          return null;
        }),
        todayBorder: const BorderSide(color: NaukriColors.primaryBlue, width: 1.5),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: NaukriColors.card,
        dialBackgroundColor: NaukriColors.surfaceSoft,
        dialHandColor: NaukriColors.primaryBlue,
        hourMinuteColor: NaukriColors.primaryBlueTint,
        hourMinuteTextColor: NaukriColors.primaryBlue,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: NaukriColors.hairline),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: NaukriColors.card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: NaukriColors.primaryBlueTint,
        height: 66,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final sel = states.contains(WidgetState.selected);
          return _body(
            fontSize: 11,
            fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
            color: sel ? NaukriColors.primaryBlue : NaukriColors.slateText,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final sel = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 20,
            color: sel ? NaukriColors.primaryBlue : NaukriColors.slateText,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: NaukriColors.card,
        indicatorColor: NaukriColors.primaryBlueTint,
        selectedIconTheme: const IconThemeData(color: NaukriColors.primaryBlue, size: 20),
        unselectedIconTheme: const IconThemeData(color: NaukriColors.slateText, size: 20),
        selectedLabelTextStyle: _body(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: NaukriColors.primaryBlue,
        ),
        unselectedLabelTextStyle: _body(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: NaukriColors.slateText,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        indicatorColor: NaukriColors.primaryBlue,
        indicatorSize: TabBarIndicatorSize.label,
        labelColor: NaukriColors.primaryBlue,
        unselectedLabelColor: NaukriColors.slateText,
        dividerColor: NaukriColors.hairline,
        dividerHeight: 1,
        labelStyle: _heading(fontSize: 13.5, fontWeight: FontWeight.w700),
        unselectedLabelStyle: _heading(fontSize: 13.5, fontWeight: FontWeight.w500),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : NaukriColors.mutedText),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? NaukriColors.primaryBlue : const Color(0xFFE2E8F0)),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? NaukriColors.primaryBlue : null),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? NaukriColors.primaryBlue : NaukriColors.mutedText),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: NaukriColors.navyInk,
        contentTextStyle: _body(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dividerTheme: const DividerThemeData(
        color: NaukriColors.hairline,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: NaukriColors.card,
        hoverColor: Colors.transparent,
        focusColor: Colors.transparent,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: const TextStyle(color: NaukriColors.mutedText, fontSize: 13.5),
        labelStyle: const TextStyle(color: NaukriColors.slateText, fontSize: 13.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: NaukriColors.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: NaukriColors.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: NaukriColors.primaryBlue, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: NaukriColors.rose),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: NaukriColors.primaryBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          shape: const StadiumBorder(),
          textStyle: _heading(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: NaukriColors.primaryBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          shape: const StadiumBorder(),
          textStyle: _heading(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: NaukriColors.primaryBlue,
          side: const BorderSide(color: NaukriColors.primaryBlue),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: const StadiumBorder(),
          textStyle: _heading(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: const Color(0xFFF8FAFC),
        selectedColor: NaukriColors.primaryBlueTint,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        side: const BorderSide(color: NaukriColors.hairline),
        shape: const StadiumBorder(),
        labelStyle: const TextStyle(fontSize: 13, color: NaukriColors.slateText),
      ),
    );
  }
}
