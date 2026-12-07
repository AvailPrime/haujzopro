import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:universal_html/html.dart' as html;

import '../../../../commons/widgets/loader/avail_custom_loader.dart';
import '../../../../commons/widgets/loader/loaders.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/constants/image_strings.dart';
import '../../../../utils/formatters/formatter.dart';
import '../../../../utils/helpers/helper_functions.dart';
import '../models/booking_model.dart';

class ReceiptGenerator {
  static pw.Font? _cachedFontRegular;
  static pw.Font? _cachedFontBold;
  static pw.MemoryImage? _cachedLogoImage;

  /// Receipts are strictly eligible ONLY for completed/delivered trips — never cancelled or active trips.
  static bool isReceiptEligible(BookingModel booking) {
    return booking.isCompletedStatus && !booking.isCancelledStatus && !booking.isCancelledRecord;
  }

  /// Generates a professional Freight Receipt PDF document for a given completed booking
  static Future<Uint8List> generateReceiptPdf(BookingModel booking) async {
    if (!isReceiptEligible(booking)) {
      throw StateError('Official freight receipts are only available for completed and delivered trips.');
    }

    final pdf = pw.Document();

    // Cache and load app logo for receipt header branding (instant 0ms on repeat)
    if (_cachedLogoImage == null) {
      try {
        final ByteData logoData = await rootBundle.load(AvailImages.appLogo);
        _cachedLogoImage = pw.MemoryImage(logoData.buffer.asUint8List());
      } catch (_) {
        try {
          final ByteData logoData = await rootBundle.load('assets/logos/launch_logo.png');
          _cachedLogoImage = pw.MemoryImage(logoData.buffer.asUint8List());
        } catch (_) {}
      }
    }
    final logoImage = _cachedLogoImage;

    final gross = booking.price;

    // Resolve dynamic platform fee and journey category without blocking Firestore network calls
    double commission = 0.0;
    double commissionPercent = 15.0;
    String journeyCategory = booking.journeyCategory;

    if (booking.platformFee != null && booking.platformFee! > 0) {
      commission = booking.platformFee!;
      commissionPercent = booking.platformCommissionPercent ??
          (gross > 0 ? (commission / gross) * 100.0 : 15.0);
    } else {
      // Deterministic calculation based on distance tiers with 0ms network latency
      if (booking.distance > 100) {
        journeyCategory = 'Long Haul Interstate';
        commissionPercent = 12.0;
      } else if (booking.distance > 30) {
        journeyCategory = 'Regional Delivery';
        commissionPercent = 14.0;
      } else {
        journeyCategory = 'Intra-City Delivery';
        commissionPercent = 15.0;
      }
      commission = double.parse((gross * (commissionPercent / 100.0)).toStringAsFixed(2));
    }

    final netPayout = double.parse((gross - commission).toStringAsFixed(2));
    final isPaidOnline = booking.isPaidOnline;
    final String paymentStatusLabel = isPaidOnline
        ? 'PAYMENT: ONLINE PAID'
        : booking.isPaidCash
            ? 'PAYMENT: PAID IN CASH'
            : booking.isCashPendingConfirmation
                ? 'PAYMENT: CASH (PENDING CONFIRM)'
                : booking.isCashDisputed
                    ? 'PAYMENT: CASH DISPUTED'
                    : 'PAYMENT: CASH ON DELIVERY';
    final PdfColor paymentStatusColor = isPaidOnline
        ? PdfColors.blue900
        : booking.isPaidCash
            ? PdfColors.green900
            : booking.isCashDisputed
                ? PdfColors.red900
                : PdfColors.orange900;
    final dateStr = DateFormat('dd MMM yyyy, hh:mm a').format(booking.timestamp);

    // Cache and load Unicode-safe bundled TTF fonts from local assets
    if (_cachedFontRegular == null) {
      try {
        final regData = await rootBundle.load('assets/fonts/Poppins-Regular.ttf');
        _cachedFontRegular = pw.Font.ttf(regData);
      } catch (_) {}
    }
    if (_cachedFontBold == null) {
      try {
        final boldData = await rootBundle.load('assets/fonts/Poppins-Bold.ttf');
        _cachedFontBold = pw.Font.ttf(boldData);
      } catch (_) {}
    }

    final fontRegular = _cachedFontRegular;
    final fontBold = _cachedFontBold;

    // Sanitize currency symbols (e.g. Ghana Cedi ₵ -> GHS) to guarantee 100% PDF renderer compatibility
    final rawCurrency = AvailFormatter.currencyCode;
    final currencyCode = rawCurrency.replaceAll('₵', 'GHS').replaceAll('GH₵', 'GHS').replaceAll('GH¢', 'GHS').replaceAll('¢', 'GHS').trim();
    final grossStr = '$currencyCode ${AvailFormatter.formatConvertedAmount(gross)}'.replaceAll('₵', 'GHS').replaceAll('GH₵', 'GHS').replaceAll('GH¢', 'GHS').replaceAll('¢', 'GHS');
    final commStr = '$currencyCode ${AvailFormatter.formatConvertedAmount(commission)}'.replaceAll('₵', 'GHS').replaceAll('GH₵', 'GHS').replaceAll('GH¢', 'GHS').replaceAll('¢', 'GHS');
    final netStr = '$currencyCode ${AvailFormatter.formatConvertedAmount(netPayout)}'.replaceAll('₵', 'GHS').replaceAll('GH₵', 'GHS').replaceAll('GH¢', 'GHS').replaceAll('¢', 'GHS');

    String shortId = booking.bookingId;
    if (shortId.isEmpty) {
      if (booking.id.startsWith('cx_')) {
        final parts = booking.id.split('_');
        shortId = parts.length > 1 ? parts[1] : booking.id;
      } else {
        shortId = booking.id;
      }
    }
    if (shortId.length > 8 && !shortId.contains('-')) {
      shortId = shortId.substring(0, 8).toUpperCase();
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: (fontRegular != null && fontBold != null)
            ? pw.ThemeData.withFont(
                base: fontRegular,
                bold: fontBold,
              )
            : null,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            // Header Section with Official Haujzo Pro Branding & Logo
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    if (logoImage != null)
                      pw.Container(
                        width: 48,
                        height: 48,
                        margin: const pw.EdgeInsets.only(right: 12),
                        child: pw.Image(logoImage),
                      ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'HAUJZO PRO',
                          style: pw.TextStyle(
                            fontSize: 20,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.amber900,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'COMMERCIAL FREIGHT LOGISTICS',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.grey700,
                            letterSpacing: 1.1,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'OFFICIAL FREIGHT DELIVERY RECEIPT',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.amber800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey200,
                        borderRadius: pw.BorderRadius.circular(6),
                      ),
                      child: pw.Text(
                        'TRIP REF: #$shortId',
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Date: $dateStr',
                      style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
                    ),
                  ],
                ),
              ],
            ),

            pw.SizedBox(height: 16),
            pw.Divider(thickness: 1, color: PdfColors.grey300),
            pw.SizedBox(height: 16),

            // Status Banner
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColors.green50,
                border: pw.Border.all(color: PdfColors.green400, width: 1),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'STATUS: FREIGHT DELIVERED & COMPLETED',
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.green900,
                    ),
                  ),
                  pw.Text(
                    paymentStatusLabel,
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: paymentStatusColor,
                    ),
                  ),
                ],
              ),
            ),

            pw.SizedBox(height: 20),

            // Route & Contact Matrix
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Origin / Shipper Column
                pw.Expanded(
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(12),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.grey100,
                      borderRadius: pw.BorderRadius.circular(8),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'PICKUP / SHIPPER',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.green800,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          booking.senderName.isNotEmpty ? booking.senderName : 'Shipper Contact',
                          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
                        ),
                        if (booking.senderPhone.isNotEmpty)
                          pw.Text('Tel: ${booking.senderPhone}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800)),
                        pw.SizedBox(height: 6),
                        pw.Text('Address:', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
                        pw.Text(
                          booking.pickupAddress.isNotEmpty ? booking.pickupAddress : 'Pickup Location',
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ),
                pw.SizedBox(width: 12),
                // Destination / Consignee Column
                pw.Expanded(
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(12),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.grey100,
                      borderRadius: pw.BorderRadius.circular(8),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'DROPOFF / RECEIVER',
                          style: pw.TextStyle(
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.red800,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          booking.receiverName.isNotEmpty ? booking.receiverName : 'Consignee Contact',
                          style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
                        ),
                        if (booking.receiverPhone.isNotEmpty)
                          pw.Text('Tel: ${booking.receiverPhone}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800)),
                        pw.SizedBox(height: 6),
                        pw.Text('Address:', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
                        pw.Text(
                          booking.dropoffAddress.isNotEmpty ? booking.dropoffAddress : 'Dropoff Location',
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            pw.SizedBox(height: 16),

            // Freight Specifications Table
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey300),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('CARGO SPECIFICATIONS', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
                  pw.SizedBox(height: 8),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text('Truck Type: ${booking.truckType.toUpperCase()}', style: const pw.TextStyle(fontSize: 10)),
                      pw.Text('Cargo Category: ${booking.cargoType}', style: const pw.TextStyle(fontSize: 10)),
                      pw.Text('Weight: ${booking.weight} kg', style: const pw.TextStyle(fontSize: 10)),
                    ],
                  ),
                  if (booking.containerSize.isNotEmpty && booking.containerSize != 'None') ...[
                    pw.SizedBox(height: 4),
                    pw.Text('Container: ${booking.containerSize} (${booking.containerStatus})', style: const pw.TextStyle(fontSize: 10)),
                  ],
                ],
              ),
            ),

            pw.SizedBox(height: 20),

            // Financial Fare Table
            pw.Text('FINANCIAL FARE & PAYOUT BREAKDOWN', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.grey900)),
            pw.SizedBox(height: 8),

            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 1),
              columnWidths: {
                0: const pw.FlexColumnWidth(3),
                1: const pw.FlexColumnWidth(1.5),
              },
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Text('Description', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Align(
                        alignment: pw.Alignment.centerRight,
                        child: pw.Text('Amount ($currencyCode)', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
                pw.TableRow(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Text('Gross Freight Fare', style: const pw.TextStyle(fontSize: 10)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Align(
                        alignment: pw.Alignment.centerRight,
                        child: pw.Text(grossStr, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
                pw.TableRow(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Platform Service Fee (${commissionPercent.toStringAsFixed(0)}%)', style: const pw.TextStyle(fontSize: 10, color: PdfColors.red800)),
                          if (journeyCategory.isNotEmpty) ...[
                            pw.SizedBox(height: 2),
                            pw.Text('Category: $journeyCategory', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
                          ],
                        ],
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Align(
                        alignment: pw.Alignment.centerRight,
                        child: pw.Text('- $commStr', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.red800)),
                      ),
                    ),
                  ],
                ),
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.green50),
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Text('Net Driver Earnings / Payout', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Align(
                        alignment: pw.Alignment.centerRight,
                        child: pw.Text(netStr, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            pw.SizedBox(height: 24),

            // Footer Note
            pw.Divider(thickness: 1, color: PdfColors.grey300),
            pw.SizedBox(height: 8),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Generated electronically by Haujzo Pro Driver App', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
                pw.Text('Official Freight Document', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
              ],
            ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  /// Trigger PDF preview / download / share dialog on device
  static Future<void> downloadOrShareReceipt(BuildContext context, BookingModel booking) async {
    if (!isReceiptEligible(booking)) {
      AvailLoaders.warningSnackBar(
        title: 'Receipt Unavailable',
        message: 'Official freight receipts cannot be generated or downloaded for cancelled or incomplete trips.',
      );
      return;
    }

    try {
      if (Get.isDialogOpen ?? false) Get.back();

      // Show the branded loader dialog matching avail_Ecommerce_Admin_Panel
      Get.dialog(
        PopScope(
          canPop: false,
          child: Container(
            color: (Get.context != null && AvailHelperFunctions.isDarkMode(Get.context!))
                ? Colors.black.withValues(alpha: 0.7)
                : AvailColors.darkergrey.withValues(alpha: 0.5),
            height: double.infinity,
            width: double.infinity,
            child: const AvailCustomLoader(
              text: 'Preparing Freight Receipt...',
              showCard: true,
            ),
          ),
        ),
        barrierDismissible: false,
      );

      // Yield to the Flutter engine/browser event loop so the modal renders
      // and starts its animation before synchronous PDF byte construction begins
      await Future<void>.delayed(const Duration(milliseconds: 150));

      // Generate the PDF document
      final pdfBytes = await generateReceiptPdf(booking);

      // Close the loader dialog
      if (Get.isDialogOpen ?? false) {
        Get.back();
      }

      String shortId = booking.bookingId;
      if (shortId.isEmpty) {
        if (booking.id.startsWith('cx_')) {
          final parts = booking.id.split('_');
          shortId = parts.length > 1 ? parts[1] : booking.id;
        } else {
          shortId = booking.id;
        }
      }
      if (shortId.length > 8 && !shortId.contains('-')) {
        shortId = shortId.substring(0, 8).toUpperCase();
      }

      final filename = 'Haujzo_Freight_Receipt_$shortId.pdf';
      if (kIsWeb) {
        // Direct browser file download using universal_html matching avail_Ecommerce_Admin_Panel
        try {
          final blob = html.Blob([pdfBytes], 'application/pdf');
          final url = html.Url.createObjectUrlFromBlob(blob);
          final anchor = html.document.createElement('a') as html.AnchorElement
            ..href = url
            ..style.display = 'none'
            ..download = filename;
          html.document.body!.children.add(anchor);
          anchor.click();
          html.document.body!.children.remove(anchor);
          html.Url.revokeObjectUrl(url);
        } catch (_) {
          await Printing.sharePdf(
            bytes: pdfBytes,
            filename: filename,
          );
        }
      } else {
        await Printing.sharePdf(
          bytes: pdfBytes,
          filename: filename,
        );
      }

      AvailLoaders.successSnackBar(title: 'Success', message: 'Freight receipt downloaded successfully.');
    } catch (e, stack) {
      debugPrint('[RECEIPT ERROR] $e\n$stack');
      if (Get.isDialogOpen ?? false) Get.back();
      AvailLoaders.errorSnackBar(
        title: 'Download Failed',
        message: 'Could not generate PDF receipt: $e',
      );
    }
  }
}
