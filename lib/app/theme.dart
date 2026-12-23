import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  static const ground = Color(0xFF121212);
  static const bar = Color(0xFF1C1C1C);
  static const surface = Color(0xFF262626);
  static const page = Color(0xFF000000);
  static const outline = Color(0xFF5C5C5C);
  static const divider = Color(0xFF303030);
  static const text = Color(0xFFF1F3F4);
  static const muted = Color(0xFFB0B0B0);
  static const accent = Color(0xFFFFC83D);
}

abstract final class AppText {
  static const display = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontWeight: FontWeight.w600,
    fontSize: 40,
    height: 1.1,
  );
  static const title = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontWeight: FontWeight.w600,
    fontSize: 28,
    height: 1.15,
  );
  static const strong = TextStyle(fontWeight: FontWeight.w600, fontSize: 17);
  static const small = TextStyle(color: AppColors.muted, fontSize: 14);
}

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.accent,
    onPrimary: AppColors.ground,
    secondary: AppColors.accent,
    onSecondary: AppColors.ground,
    surface: AppColors.ground,
    onSurface: AppColors.text,
    onSurfaceVariant: AppColors.muted,
    outline: AppColors.outline,
    outlineVariant: AppColors.divider,
    surfaceContainerHighest: AppColors.surface,
    surfaceContainerHigh: AppColors.surface,
    surfaceContainer: AppColors.bar,
    surfaceContainerLow: AppColors.bar,
  );
  const buttonText = TextStyle(
    fontFamily: 'Barlow',
    fontWeight: FontWeight.w600,
    fontSize: 17,
  );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Barlow',
    scaffoldBackgroundColor: AppColors.ground,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.ground,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: AppText.title,
      titleSpacing: 4,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.bar,
      indicatorColor: AppColors.accent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? AppColors.ground
              : AppColors.muted,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        textStyle: buttonText,
      ),
    ),
    // Senza, la traccia avrebbe lo stesso giallo dell'avanzamento.
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      linearTrackColor: AppColors.outline,
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: AppColors.ground,
      selectedColor: AppColors.text,
      showCheckmark: false,
      side: BorderSide(color: AppColors.outline, width: 2),
      shape: StadiumBorder(),
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    inputDecorationTheme: const InputDecorationThemeData(
      filled: true,
      fillColor: AppColors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        borderSide: BorderSide(color: AppColors.outline, width: 2),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.bar,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: AppColors.outline,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.text,
      contentTextStyle: TextStyle(
        fontFamily: 'Barlow',
        fontSize: 16,
        color: AppColors.ground,
      ),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
