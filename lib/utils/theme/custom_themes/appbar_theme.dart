import 'package:flutter/material.dart';
import '../../constants/colors.dart';

class AvailAppBarTheme {
  AvailAppBarTheme._();

  static const lightappbartheme = AppBarTheme(
    elevation: 0,
    centerTitle: false,
    scrolledUnderElevation: 0,
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    iconTheme: IconThemeData(color: AvailColors.black, size: 22),
    actionsIconTheme: IconThemeData(color: AvailColors.black, size: 22),
    titleTextStyle: TextStyle(
      fontSize: 18.0,
      fontWeight: FontWeight.w800,
      color: AvailColors.black,
      letterSpacing: 0.2,
      fontFamily: 'Poppins',
    ),
  );

  static const darkappbartheme = AppBarTheme(
    elevation: 0,
    centerTitle: false,
    scrolledUnderElevation: 0,
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    iconTheme: IconThemeData(color: Colors.white, size: 22),
    actionsIconTheme: IconThemeData(color: Colors.white, size: 22),
    titleTextStyle: TextStyle(
      fontSize: 18.0,
      fontWeight: FontWeight.w800,
      color: Colors.white,
      letterSpacing: 0.2,
      fontFamily: 'Poppins',
    ),
  );
}
