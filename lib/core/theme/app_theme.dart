import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../feel/feel_splash.dart';

/// Đen, trắng, xám; đỏ chỉ dùng để nhấn và báo việc không thể hoàn tác.
abstract final class AppTheme {
  static const Color accent = Color(0xFFD71921);

  static final ThemeData light = _build(
    Brightness.light,
    page: const Color(0xFFF1F1F0),
    surface: const Color(0xFFFFFFFF),
    line: const Color(0xFFDEDEDC),
    text: const Color(0xFF0C0C0D),
    muted: const Color(0xFF626265),
    onText: const Color(0xFFFFFFFF),
    danger: const Color(0xFFC9151D),
    dots: const Color(0xFFD3D3D1),
  );

  static final ThemeData dark = _build(
    Brightness.dark,
    page: const Color(0xFF050506),
    surface: const Color(0xFF121315),
    line: const Color(0xFF26282D),
    text: const Color(0xFFF7F8F8),
    muted: const Color(0xFF9A9EA6),
    onText: const Color(0xFF08090A),
    danger: const Color(0xFFFF6166),
    dots: const Color(0xFF1B1C20),
  );

  static ThemeData _build(
    Brightness brightness, {
    required Color page,
    required Color surface,
    required Color line,
    required Color text,
    required Color muted,
    required Color onText,
    required Color danger,
    required Color dots,
  }) {
    final isLight = brightness == Brightness.light;
    final scheme = ColorScheme(
      brightness: brightness,
      primary: text,
      onPrimary: onText,
      primaryContainer: line,
      onPrimaryContainer: text,
      secondary: text,
      onSecondary: onText,
      secondaryContainer: line,
      onSecondaryContainer: text,
      error: danger,
      onError: onText,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: muted,
      surfaceContainerLowest: surface,
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surface,
      surfaceContainerHighest: surface,
      outline: muted,
      outlineVariant: line,
      surfaceDim: dots,
      surfaceTint: Colors.transparent,
      inverseSurface: text,
      onInverseSurface: onText,
      inversePrimary: onText,
    );

    RoundedRectangleBorder shape(double radius) =>
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    OutlineInputBorder field(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: color, width: 1.5),
    );
    const button = TextStyle(
      fontFamily: _sans,
      fontSize: 16,
      fontWeight: FontWeight.w600,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: _sans,
      scaffoldBackgroundColor: page,
      dividerColor: line,
      splashFactory: const FeelSplashFactory(),
      // Tiếng "tách" sẵn có của Android sẽ chồng lên tiếng của app.
      listTileTheme: const ListTileThemeData(enableFeedback: false),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: text,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: isLight
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
        titleTextStyle: TextStyle(
          fontFamily: _sans,
          color: text,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: line),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        labelStyle: TextStyle(color: muted),
        floatingLabelStyle: TextStyle(color: muted),
        hintStyle: TextStyle(color: muted),
        prefixIconColor: muted,
        suffixIconColor: text,
        errorMaxLines: 5,
        border: field(line),
        enabledBorder: field(line),
        disabledBorder: field(line),
        focusedBorder: field(text),
        errorBorder: field(danger),
        focusedErrorBorder: field(danger),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          enableFeedback: false,
          minimumSize: const Size.fromHeight(54),
          shape: shape(18),
          textStyle: button,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          enableFeedback: false,
          backgroundColor: surface,
          foregroundColor: text,
          minimumSize: const Size.fromHeight(54),
          side: BorderSide(color: line),
          shape: shape(18),
          textStyle: button,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          enableFeedback: false,
          foregroundColor: text,
          minimumSize: const Size(48, 48),
          shape: shape(14),
          textStyle: button.copyWith(fontSize: 15, fontWeight: FontWeight.w500),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(enableFeedback: false, shape: shape(14)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        enableFeedback: false,
        color: surface,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: line),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBarrierColor: Colors.black54,
        dragHandleColor: line,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: text,
        contentTextStyle: TextStyle(
          fontFamily: _sans,
          color: onText,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
        shape: shape(18),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: text,
        refreshBackgroundColor: surface,
      ),
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          color: text,
          fontSize: 32,
          fontWeight: FontWeight.w600,
          height: 1.1,
          letterSpacing: -1.1,
        ),
        headlineSmall: TextStyle(
          color: text,
          fontSize: 24,
          fontWeight: FontWeight.w600,
          height: 1.2,
          letterSpacing: -0.7,
        ),
        titleLarge: TextStyle(
          color: text,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
        ),
        titleMedium: TextStyle(
          color: text,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
        bodyLarge: TextStyle(
          color: text,
          fontSize: 16,
          height: 1.45,
          letterSpacing: 0,
        ),
        bodyMedium: TextStyle(
          color: muted,
          fontSize: 15,
          height: 1.45,
          letterSpacing: 0,
        ),
        bodySmall: TextStyle(
          color: muted,
          fontSize: 13,
          height: 1.4,
          letterSpacing: 0,
        ),
        // Ngày giờ và mã số.
        labelSmall: TextStyle(
          fontFamily: 'Space Mono',
          color: muted,
          fontSize: 12,
          height: 1.5,
          letterSpacing: -0.2,
        ),
      ),
    );
  }

  static const _sans = 'Space Grotesk';
}
