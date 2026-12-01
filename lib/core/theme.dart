import 'package:material_ui/material_ui.dart';

/// Single source of truth for colours (dark theme from the design canvas).
class AppColors {
  AppColors._();
  static const bg = Color(0xFF0B1120);
  static const surface = Color(0xFF151D2E);
  static const surfaceHigh = Color(0xFF1E293B);
  static const field = Color(0xFF0F1626);
  static const outline = Color(0xFF334155);
  static const hairline = Color(0x14FFFFFF);
  static const navBar = Color(0xFF111827);

  static const text = Color(0xFFF1F5F9);
  static const textSoft = Color(0xFFCBD5E1);
  static const muted = Color(0xFF94A3B8);
  static const faint = Color(0xFF64748B);

  static const primary = Color(0xFF2563EB); // filled buttons (white text passes 4.5:1)
  static const accent = Color(0xFF60A5FA); // links, highlights
  static const selected = Color(0x383B82F6);
  static const highlightBorder = Color(0x5960A5FA); // highlighted card outline
  static const avatarBg = Color(0xFF1E3A8A);
  static const avatarText = Color(0xFFDBEAFE);

  // Semantic money colours (text).
  static const income = Color(0xFF34D399);
  static const expense = Color(0xFFF87171);
  static const invest = Color(0xFF60A5FA);
  static const warn = Color(0xFFFBBF24);
  static const receivable = Color(0xFFA3E635);

  // Chart series (validated with the dataviz checker on [surface]).
  static const chartIncome = Color(0xFF3B82F6);
  static const chartExpense = Color(0xFFEA580C);
  static const bar = Color(0xFF3B82F6);
}

class AppSpace {
  AppSpace._();
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 20.0;
  static const radius = 16.0;
  static const fieldRadius = 10.0;
  static const page = EdgeInsets.fromLTRB(16, 4, 16, 120);
}

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.primary,
    onPrimary: Colors.white,
    secondary: AppColors.accent,
    surface: AppColors.bg,
    onSurface: AppColors.text,
    error: AppColors.expense,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'IBMPlexSans');
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      centerTitle: true,
      titleTextStyle: TextStyle(fontFamily: 'IBMPlexSans', fontSize: 20, fontWeight: FontWeight.w600, color: AppColors.text),
    ),
    textTheme: base.textTheme.apply(bodyColor: AppColors.text, displayColor: AppColors.text),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.field,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      hintStyle: const TextStyle(color: AppColors.faint),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpace.fieldRadius),
        borderSide: const BorderSide(color: AppColors.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpace.fieldRadius),
        borderSide: const BorderSide(color: AppColors.chartIncome, width: 2),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppSpace.fieldRadius)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.navBar,
      indicatorColor: AppColors.selected,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: 'IBMPlexSans',
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? AppColors.text : AppColors.muted,
          )),
      iconTheme: WidgetStateProperty.resolveWith((s) =>
          IconThemeData(color: s.contains(WidgetState.selected) ? AppColors.text : AppColors.muted)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontFamily: 'IBMPlexSans', fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accent,
        minimumSize: const Size(44, 44),
        textStyle: const TextStyle(fontFamily: 'IBMPlexSans', fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ),
    dialogTheme: const DialogThemeData(backgroundColor: AppColors.surface),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: AppColors.field, surfaceTintColor: Colors.transparent),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// Tabular figures so ₹ amounts line up.
const tabular = [FontFeature.tabularFigures()];

/// Shared text styles (DRY: no ad-hoc TextStyles in views).
class AppText {
  AppText._();
  static const cardTitle = TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.text);
  static const rowLabel = TextStyle(fontSize: 14, fontWeight: FontWeight.w500);
  static const label = TextStyle(fontSize: 12, color: AppColors.muted);
  static const tag = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
  static const body = TextStyle(fontSize: 14, color: AppColors.textSoft, height: 1.45);
  static const small = TextStyle(fontSize: 13, color: AppColors.muted);
  static const value = TextStyle(fontSize: 20, fontWeight: FontWeight.w600, fontFeatures: tabular);
  static const hero = TextStyle(fontSize: 44, fontWeight: FontWeight.w600, letterSpacing: -0.5, fontFeatures: tabular);
  static const num = TextStyle(fontSize: 14, fontFeatures: tabular);
}
