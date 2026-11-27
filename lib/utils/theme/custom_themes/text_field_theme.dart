import 'package:flutter/material.dart';
import '../../constants/colors.dart';

class AvailTextFormFieldTheme {
  AvailTextFormFieldTheme._();

  static InputDecorationTheme lightinputdecorationtheme = InputDecorationTheme(
    errorMaxLines: 3,
    prefixIconColor: AvailColors.darkgrey,
    suffixIconColor: AvailColors.darkgrey,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    labelStyle: const TextStyle().copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: AvailColors.darkgrey,
      fontFamily: 'Poppins',
    ),
    hintStyle: const TextStyle().copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      color: const Color(0xFF94A3B8),
      fontFamily: 'Poppins',
    ),
    errorStyle: const TextStyle().copyWith(
      fontStyle: FontStyle.normal,
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: AvailColors.error,
      fontFamily: 'Poppins',
    ),
    floatingLabelStyle: const TextStyle().copyWith(
      color: AvailColors.primary,
      fontWeight: FontWeight.w600,
      fontFamily: 'Poppins',
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(width: 1, color: AvailColors.borderprimary),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(width: 1, color: AvailColors.borderprimary),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(width: 1.8, color: AvailColors.primary),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(width: 1.2, color: AvailColors.error),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(width: 1.8, color: AvailColors.error),
    ),
  );

  static InputDecorationTheme darkinputdecorationtheme = InputDecorationTheme(
    errorMaxLines: 3,
    prefixIconColor: Colors.grey.shade400,
    suffixIconColor: Colors.grey.shade400,
    filled: true,
    fillColor: const Color(0xFF1E293B),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    labelStyle: const TextStyle().copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: Colors.grey.shade400,
      fontFamily: 'Poppins',
    ),
    hintStyle: const TextStyle().copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      color: Colors.grey.shade600,
      fontFamily: 'Poppins',
    ),
    errorStyle: const TextStyle().copyWith(
      fontStyle: FontStyle.normal,
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: AvailColors.error,
      fontFamily: 'Poppins',
    ),
    floatingLabelStyle: const TextStyle().copyWith(
      color: AvailColors.primary,
      fontWeight: FontWeight.w600,
      fontFamily: 'Poppins',
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(width: 1, color: Color(0xFF334155)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(width: 1, color: Color(0xFF334155)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(width: 1.8, color: AvailColors.primary),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(width: 1.2, color: AvailColors.error),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(width: 1.8, color: AvailColors.error),
    ),
  );
}
