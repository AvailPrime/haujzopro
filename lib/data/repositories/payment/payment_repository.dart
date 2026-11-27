import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../features/shop/models/payment_details_model.dart';
import '../authentication/authentication_repository.dart';

class PaymentRepository {
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  /// Get current driver ID
  String _getDriverId() {
    final authUser = AuthenticationRepository.instance.authUser;
    if (authUser == null) throw 'User not authenticated. Please log in again.';
    return authUser.uid;
  }

  /// ================= STORE PAYMENT DETAILS =================
  Future<String> storePaymentDetails(PaymentDetailsModel paymentDetails) async {
    try {
      final driverId = _getDriverId();

      final paymentRef = await _firestore
          .collection('drivers')
          .doc(driverId)
          .collection('payment_methods')
          .add(paymentDetails.toJson());

      return paymentRef.id;
    } catch (e) {
      throw 'Error saving payment details: $e';
    }
  }

  /// ================= UPDATE ACCOUNT NAME =================
  Future<void> updatePaymentAccountName(String paymentId, String accountName) async {
    try {
      final driverId = _getDriverId();
      await _firestore
          .collection('drivers')
          .doc(driverId)
          .collection('payment_methods')
          .doc(paymentId)
          .set({'accountName': accountName.trim()}, SetOptions(merge: true));
    } catch (e) {
      throw 'Error updating account name: $e';
    }
  }

  /// ================= UPDATE PAYMENT DETAILS =================
  Future<void> updatePaymentDetails(PaymentDetailsModel paymentDetails) async {
    try {
      final driverId = _getDriverId();
      await _firestore
          .collection('drivers')
          .doc(driverId)
          .collection('payment_methods')
          .doc(paymentDetails.id)
          .set(paymentDetails.toJson(), SetOptions(merge: true));
    } catch (e) {
      throw 'Error updating payment details: $e';
    }
  }

  /// ================= FETCH SAVED PAYMENTS =================
  Future<List<PaymentDetailsModel>> fetchSavedPayments() async {
    try {
      final driverId = _getDriverId();

      final snapshot = await _firestore
          .collection('drivers')
          .doc(driverId)
          .collection('payment_methods')
          .orderBy('createdAt', descending: true)
          .get();

      return snapshot.docs
          .map((doc) => PaymentDetailsModel.fromDocumentSnapshot(doc))
          .toList();
    } catch (e) {
      throw 'Error fetching payment details: $e';
    }
  }

  /// ================= DELETE PAYMENT METHOD =================
  Future<void> deletePaymentMethod(String paymentId) async {
    try {
      final driverId = _getDriverId();

      await _firestore
          .collection('drivers')
          .doc(driverId)
          .collection('payment_methods')
          .doc(paymentId)
          .delete();
    } catch (e) {
      throw 'Error deleting payment method: $e';
    }
  }

  /// ================= SAVE AUTHORIZATION TOKEN (AFTER CARD PAYMENT) =================
  Future<void> saveAuthorization({
    required String driverId,
    required String authorizationCode,
    required String last4,
    required String brand,
    required int expMonth,
    required int expYear,
  }) async {
    try {
      await _firestore
          .collection('drivers')
          .doc(driverId)
          .collection('payment_methods')
          .doc(authorizationCode)
          .set({
        'method': {
          'type': 'card',
          'name': 'Card Payment',
          'code': 'card',
        },
        'authorizationCode': authorizationCode,
        'last4': last4,
        'brand': brand,
        'expMonth': expMonth,
        'expYear': expYear,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Ignore silent logging in production
    }
  }
}
