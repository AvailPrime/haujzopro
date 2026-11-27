import 'package:intl/intl.dart';
import '../../features/personalization/controllers/localization_controller.dart';

class AvailFormatter {
  AvailFormatter._();

  static String formatDate(DateTime? date) {
    date ??= DateTime.now();
    return DateFormat('dd-MMM-yyyy').format(date);
  }

  /// Formats base USD amount stored in Firebase into user's active local currency with symbol
  static String formatCurrency(double usdAmount) {
    try {
      return LocalizationController.instance.getFormattedPrice(usdAmount);
    } catch (_) {}
    return 'GH¢ ${(usdAmount * 15.5).toStringAsFixed(2)}';
  }

  /// Formats base USD amount returning only the converted numerical string (2 decimal places)
  static String formatConvertedAmount(double usdAmount) {
    try {
      return LocalizationController.instance.getConvertedPrice(usdAmount).toStringAsFixed(2);
    } catch (_) {}
    return (usdAmount * 15.5).toStringAsFixed(2);
  }

  /// Gets the currently active currency symbol (e.g. GH¢, $, ₦)
  static String get currencySymbol {
    try {
      final loc = LocalizationController.instance;
      return LocalizationController.sanitizeSymbol(
        loc.selectedCurrencySymbol.value,
        loc.selectedCurrency.value,
      );
    } catch (_) {}
    return 'GH¢';
  }

  /// Gets the currently active currency code (e.g. GHS, USD, NGN)
  static String get currencyCode {
    try {
      return LocalizationController.instance.selectedCurrency.value;
    } catch (_) {}
    return 'GHS';
  }

  static String formatPhoneNumber(String phoneNumber) {
    if (phoneNumber.length == 10) {
      return '(${phoneNumber.substring(0, 3)}) ${phoneNumber.substring(3, 6)}-${phoneNumber.substring(6)}';
    }
    return phoneNumber;
  }
}
