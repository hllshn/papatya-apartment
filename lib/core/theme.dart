import 'package:flutter/material.dart';

/// Referans ekranlardaki renk paleti
class AppColors {
  static const navy = Color(0xFF4A5D7E); // AppBar
  static const navyDark = Color(0xFF34435E);
  static const bg = Color(0xFFF3F3F8);
  static const card = Colors.white;
  static const text = Color(0xFF1F2430);
  static const muted = Color(0xFF6B7280);
  static const border = Color(0xFFE4E6EE);
  static const green = Color(0xFF2E9D47);
  static const greenSoft = Color(0xFFE6F4EA);
  static const red = Color(0xFFE53935);
  static const redSoft = Color(0xFFFDECEC);
  static const orange = Color(0xFFF57C00);
  static const orangeSoft = Color(0xFFFFF1E2);
  static const blue = Color(0xFF1E6FD9);
  static const blueSoft = Color(0xFFE5EEFB);
  static const purple = Color(0xFF8E24AA);
  static const purpleSoft = Color(0xFFF3E5F5);
  static const teal = Color(0xFF00897B);
  static const tealSoft = Color(0xFFE0F2EF);
  static const whatsapp = Color(0xFF25D366);
  static const grey = Color(0xFF9AA0AC);
  static const greySoft = Color(0xFFEDEEF2);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.navy,
    primary: AppColors.navy,
    surface: AppColors.bg,
    error: AppColors.red,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'NotoSans');
  final radius = BorderRadius.circular(14);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.navy,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: 'NotoSans', fontSize: 21, fontWeight: FontWeight.w700, color: Colors.white),
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: AppColors.navy.withValues(alpha: 0.12),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? AppColors.navy : AppColors.muted,
          )),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? AppColors.navy : AppColors.muted)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: radius, borderSide: const BorderSide(color: AppColors.border)),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: const BorderSide(color: AppColors.border)),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: const BorderSide(color: AppColors.navy, width: 1.6)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontFamily: 'NotoSans', fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        foregroundColor: AppColors.navy,
        side: const BorderSide(color: AppColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontFamily: 'NotoSans', fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.bg,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    dividerTheme: const DividerThemeData(color: AppColors.border, space: 1),
  );
}
