import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

/// Secure client wrapper for Didit identity (KYC) & business (KYB) verification.
/// All Didit API keys, session creation, decision lookups, and duplicate-identity
/// fraud checks execute strictly server-side inside authenticated Cloud Functions.
class DiditVerificationService extends GetxController {
  static DiditVerificationService get instance => Get.find();

  final FirebaseFunctions _functions = FirebaseFunctions.instance;

  /// Creates a Didit verification session via the authenticated `createDiditSession`
  /// Cloud Function and returns `{ url, sessionId, vendorData, isKyb }`.
  Future<Map<String, dynamic>> createVerificationSession({bool? isKyb}) async {
    try {
      final callable = _functions.httpsCallable('createDiditSession');
      final result = await callable.call<dynamic>({
        if (isKyb != null) 'isKyb': isKyb,
      });

      final data = result.data;
      if (data is Map) {
        return Map<String, dynamic>.from(data);
      }
      throw Exception('Invalid response from verification server.');
    } on FirebaseFunctionsException catch (e) {
      debugPrint('[DIDIT CF CREATE SESSION ERROR] code=${e.code} message=${e.message}');
      rethrow;
    } catch (e, stackTrace) {
      debugPrint('[DIDIT CF CREATE SESSION EXCEPTION] $e\n$stackTrace');
      rethrow;
    }
  }

  /// Authoritatively syncs the caller's Didit verification status server-side via
  /// `syncDiditVerification` (which also runs duplicate ID/CDL anti-fraud checks).
  Future<Map<String, dynamic>> syncVerificationStatus({
    bool? isKyb,
    String? expectedVendorSession,
    String? expectedSessionId,
  }) async {
    try {
      final callable = _functions.httpsCallable('syncDiditVerification');
      final payload = <String, dynamic>{
        if (isKyb != null) 'isKyb': isKyb,
        if (expectedVendorSession != null && expectedVendorSession.trim().isNotEmpty)
          'expectedVendorSession': expectedVendorSession.trim(),
        if (expectedSessionId != null && expectedSessionId.trim().isNotEmpty)
          'expectedSessionId': expectedSessionId.trim(),
      };
      final result = await callable.call<dynamic>(payload.isEmpty ? null : payload);

      final data = result.data;
      if (data is Map) {
        return Map<String, dynamic>.from(data);
      }
      return <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      debugPrint('[DIDIT CF SYNC ERROR] code=${e.code} message=${e.message}');
      rethrow;
    } catch (e, stackTrace) {
      debugPrint('[DIDIT CF SYNC EXCEPTION] $e\n$stackTrace');
      rethrow;
    }
  }
}
