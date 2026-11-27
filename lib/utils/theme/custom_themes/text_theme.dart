import 'package:flutter/material.dart';

class AvailTextTheme {
  AvailTextTheme._();

  static const List<String> _fallback = ['Roboto', 'Noto Sans', 'sans-serif'];

  static const TextTheme lighttexttheme = TextTheme(
    headlineLarge: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 32.0, fontWeight: FontWeight.w800, color: Color(0xFF0F172A), letterSpacing: -0.5),
    headlineMedium: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 24.0, fontWeight: FontWeight.w700, color: Color(0xFF0F172A), letterSpacing: -0.3),
    headlineSmall: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 18.0, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),

    titleLarge: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 16.0, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
    titleMedium: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 15.0, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
    titleSmall: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 14.0, fontWeight: FontWeight.w500, color: Color(0xFF334155)),

    bodyLarge: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 14.0, fontWeight: FontWeight.w500, color: Color(0xFF0F172A)),
    bodyMedium: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 13.5, fontWeight: FontWeight.w400, color: Color(0xFF475569)),
    bodySmall: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 12.0, fontWeight: FontWeight.w400, color: Color(0xFF64748B)),

    labelLarge: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A), letterSpacing: 0.2),
    labelMedium: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 11.5, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
    labelSmall: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 10.0, fontWeight: FontWeight.w500, color: Color(0xFF94A3B8)),
  );

  static const TextTheme darktexttheme = TextTheme(
    headlineLarge: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 32.0, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.5),
    headlineMedium: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 24.0, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: -0.3),
    headlineSmall: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 18.0, fontWeight: FontWeight.w700, color: Colors.white),

    titleLarge: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 16.0, fontWeight: FontWeight.w700, color: Colors.white),
    titleMedium: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 15.0, fontWeight: FontWeight.w600, color: Colors.white),
    titleSmall: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 14.0, fontWeight: FontWeight.w500, color: Color(0xCCFFFFFF)),

    bodyLarge: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 14.0, fontWeight: FontWeight.w500, color: Colors.white),
    bodyMedium: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 13.5, fontWeight: FontWeight.w400, color: Color(0xD9FFFFFF)),
    bodySmall: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 12.0, fontWeight: FontWeight.w400, color: Color(0xA6FFFFFF)),

    labelLarge: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white, letterSpacing: 0.2),
    labelMedium: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 11.5, fontWeight: FontWeight.w500, color: Color(0xA6FFFFFF)),
    labelSmall: TextStyle(fontFamily: 'Poppins', fontFamilyFallback: _fallback, fontSize: 10.0, fontWeight: FontWeight.w500, color: Color(0x80FFFFFF)),
  );
}
