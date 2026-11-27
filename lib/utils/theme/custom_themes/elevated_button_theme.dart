import 'package:flutter/material.dart';
import '../../constants/colors.dart';

class AvailElevatedButtonTheme {
  AvailElevatedButtonTheme._();

  static final lightelevatedbuttontheme = ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      elevation: 0,
      foregroundColor: Colors.white,
      backgroundColor: AvailColors.primary,
      disabledForegroundColor: Colors.white.withValues(alpha: 0.7),
      disabledBackgroundColor: AvailColors.primary.withValues(alpha: 0.45),
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
      textStyle: const TextStyle(
        fontSize: 15,
        color: Colors.white,
        fontWeight: FontWeight.w700,
        fontFamily: 'Poppins',
        letterSpacing: 0.3,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );

  static final darkelevatedbuttontheme = ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      elevation: 0,
      foregroundColor: Colors.white,
      backgroundColor: AvailColors.primary,
      disabledForegroundColor: Colors.white.withValues(alpha: 0.7),
      disabledBackgroundColor: AvailColors.primary.withValues(alpha: 0.45),
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
      textStyle: const TextStyle(
        fontSize: 15,
        color: Colors.white,
        fontWeight: FontWeight.w700,
        fontFamily: 'Poppins',
        letterSpacing: 0.3,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
