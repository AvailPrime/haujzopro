import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

class AvailHelperFunctions {
  static Color? getColor(String value) {
    if (value == 'Green') return Colors.green;
    if (value == 'Red') return Colors.red;
    if (value == 'Blue') return Colors.blue;
    if (value == 'Pink') return Colors.pink;
    if (value == 'Grey') return Colors.grey;
    if (value == 'Purple') return Colors.purple;
    if (value == 'Black') return Colors.black;
    if (value == 'White') return Colors.white;
    if (value == 'Yellow') return Colors.yellow;
    if (value == 'Orange') return Colors.deepOrange;
    if (value == 'Brown') return Colors.brown;
    if (value == 'Teal') return Colors.teal;
    if (value == 'Indigo') return Colors.indigo;
    return null;
  }

  static void showSnackBar(String message) {
    if (Get.context != null) {
      ScaffoldMessenger.of(Get.context!).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  static void showAlert(String title, String message) {
    if (Get.context != null) {
      showDialog(
        context: Get.context!,
        builder: (BuildContext context) {
          return AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          );
        },
      );
    }
  }

  static void navigateToScreen(BuildContext context, Widget screen) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => screen),
    );
  }

  static String truncateText(String text, int maxLength) {
    if (text.length <= maxLength) {
      return text;
    } else {
      return '${text.substring(0, maxLength)}...';
    }
  }

  static bool isDarkMode(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark;
  }

  static Size screenSize() {
    return MediaQuery.maybeOf(Get.context!)?.size ?? Size.zero;
  }

  static double screenHeight() {
    return MediaQuery.maybeOf(Get.context!)?.size.height ?? 800;
  }

  static double screenWidth() {
    return MediaQuery.maybeOf(Get.context!)?.size.width ?? 400;
  }

  static String getFormattedDate(DateTime date, [String format = 'dd MMM yyyy']) {
    return DateFormat(format).format(date);
  }

  static List<T> removeDuplicates<T>(List<T> list) {
    return list.toSet().toList();
  }
}
