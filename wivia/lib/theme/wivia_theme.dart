import 'package:flutter/material.dart';

class WiviaTheme {
  // Brand Colors
  static const Color background = Color(0xFF030305);
  static const Color surface = Color(0xFF12121A);
  static const Color primary = Color(0xFF00F2FF); // Cyber Cyan
  static const Color accent = Color(0xFF9D00FF);  // Electric Violet
  static const Color success = Color(0xFF00FF94);
  static const Color error = Color(0xFFFF3D00);
  static const Color warning = Color(0xFFFFAB40);
  
  // Text Colors
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFB0B0B8);
  static const Color textMuted = Color(0xFF6E6E77);

  // Glass Properties
  static const Color glassTint = Color(0x1AFFFFFF); // 10% White
  static const Color glassBorder = Color(0x33FFFFFF); // 20% White highlight
  static const Color glassGlow = Color(0x4D00F2FF);     // 30% cyan

  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primary, accent],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  
  static const LinearGradient surfaceGradient = LinearGradient(
    colors: [surface, background],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  /// The logic for GlassCard appearance
  static BoxDecoration glassDecoration({
    required double borderRadius,
    bool showBorder = true,
    bool showGlow = false,
  }) {
    return BoxDecoration(
      color: glassTint,
      borderRadius: BorderRadius.circular(borderRadius),
      border: showBorder 
          ? Border.all(color: glassBorder, width: 1.5) 
          : null,
      boxShadow: [
        if (showGlow)
          BoxShadow(
            color: primary.withOpacity(0.15),
            blurRadius: 30,
            spreadRadius: 2,
          ),
        BoxShadow(
          color: Colors.black.withOpacity(0.2),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }

  // Define your theme data here for MaterialApp
  static ThemeData get darkTheme => ThemeData.dark().copyWith(
    scaffoldBackgroundColor: background,
    primaryColor: primary,
    colorScheme: const ColorScheme.dark(
      primary: primary,
      secondary: accent,
      surface: surface,
      background: background,
      error: error,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      iconTheme: IconThemeData(color: Colors.white),
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
    ),
    // ... other theme properties could be added here if needed
  );
}

// Support classes for GlassCard parameters
class GlassBlur {
  static const double low = 5.0;
  static const double medium = 15.0;
  static const double high = 30.0;
}

class WiviaAnimations {
  static const Duration normal = Duration(milliseconds: 400);
}
