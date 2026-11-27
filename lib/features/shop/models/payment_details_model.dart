import 'package:cloud_firestore/cloud_firestore.dart';
import 'payment_method_model.dart';

class PaymentDetailsModel {
  String id;
  final PaymentMethodModel method;

  /// MOBILE MONEY
  final String? mobileNumber;
  final String? network; // mtn, telecel, airteltigo
  final String? accountName;

  /// COMMON SAFE FIELD
  final String? last4;

  /// CARD ONLY (TOKENIZED VIA PAYSTACK)
  final String? brand;
  final int? expMonth;
  final int? expYear;

  /// PAYSTACK REUSABLE TOKEN
  final String? authorizationCode;

  final DateTime? createdAt;

  PaymentDetailsModel({
    required this.id,
    required this.method,
    this.mobileNumber,
    this.network,
    this.accountName,
    this.last4,
    this.brand,
    this.expMonth,
    this.expYear,
    this.authorizationCode,
    this.createdAt,
  });

  /// EMPTY
  static PaymentDetailsModel empty() => PaymentDetailsModel(
    id: '',
    method: PaymentMethodModel.empty(),
  );

  /// CASH ON DELIVERY
  static PaymentDetailsModel cash() => PaymentDetailsModel(
    id: 'cash_on_delivery',
    method: PaymentMethodModel(
      id: 'cash',
      name: 'Cash on Delivery (POD)',
      image: '',
      code: 'cash',
      type: 'cash',
    ),
    createdAt: DateTime(2020),
  );

  bool get isCash => id == 'cash_on_delivery' || method.type == 'cash' || method.code == 'cash';

  /// DISPLAY TITLE FOR UI
  String get displayTitle {
    if (method.type == 'card') {
      return '${brand?.toUpperCase() ?? 'Card'} •••• ${last4 ?? ''}';
    } else if (method.type == 'mobile_money') {
      final netName = method.name.isNotEmpty ? method.name : '${network?.toUpperCase() ?? 'MOMO'} Mobile Money';
      final phone = mobileNumber != null && mobileNumber!.isNotEmpty
          ? mobileNumber!
          : (last4 != null ? '•••• $last4' : '');
      return '$netName ($phone)';
    }
    return method.name.isNotEmpty ? method.name : 'Wallet';
  }

  /// NORMALIZE PHONE NUMBER (PAYSTACK / E.164 FORMAT)
  static String? normalizePhone(String? phone, [String defaultCountryPrefix = '233']) {
    if (phone == null || phone.isEmpty) return null;

    phone = phone.replaceAll(RegExp(r'[\s\-]'), '');

    if (phone.startsWith('+')) {
      return phone.substring(1);
    }

    if (phone.startsWith('0')) {
      final prefix = defaultCountryPrefix.replaceAll('+', '');
      return '$prefix${phone.substring(1)}';
    }

    return phone;
  }

  /// FIRESTORE JSON
  Map<String, dynamic> toJson() {
    if (method.type == 'card') {
      return {
        'id': id,
        'method': method.toJson(),
        'last4': last4,
        'brand': brand,
        'expMonth': expMonth,
        'expYear': expYear,
        'authorizationCode': authorizationCode,
        'createdAt': createdAt ?? DateTime.now(),
      };
    } else if (method.type == 'mobile_money') {
      final normalized = normalizePhone(mobileNumber);

      final last4Digits =
          normalized != null && normalized.length >= 4
              ? normalized.substring(normalized.length - 4)
              : null;

      return {
        'id': id,
        'method': method.toJson(),
        'mobileNumber': normalized,
        'maskedNumber': _maskMobileNumber(normalized),
        'network': network,
        if (accountName != null && accountName!.trim().isNotEmpty) 'accountName': accountName!.trim(),
        'last4': last4Digits,
        'createdAt': createdAt ?? DateTime.now(),
      };
    } else {
      return {
        'id': id,
        'method': method.toJson(),
        'createdAt': createdAt ?? DateTime.now(),
      };
    }
  }

  /// MASK SENSITIVE PHONE NUMBER FOR SAFE UI DISPLAY
  static String _maskMobileNumber(String? number) {
    if (number == null || number.length < 7) return '••••';
    final prefix = number.substring(0, 3);
    final suffix = number.substring(number.length - 4);
    return '+$prefix •••• $suffix';
  }

  /// FROM FIRESTORE DOCUMENT
  factory PaymentDetailsModel.fromDocumentSnapshot(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};

    DateTime? created;
    if (data['createdAt'] is Timestamp) {
      created = (data['createdAt'] as Timestamp).toDate();
    } else if (data['createdAt'] is String) {
      created = DateTime.tryParse(data['createdAt']);
    }

    return PaymentDetailsModel(
      id: doc.id,
      method: PaymentMethodModel.fromMap(
        data['method'] is Map<String, dynamic>
            ? data['method']
            : {'type': data['type'] ?? 'mobile_money', 'name': data['name'] ?? 'Mobile Money', 'code': data['network'] ?? 'mtn'},
      ),
      mobileNumber: data['mobileNumber']?.toString(),
      network: data['network']?.toString(),
      accountName: (data['accountName'] ?? data['accountHolderName'])?.toString(),
      last4: data['last4']?.toString(),
      brand: data['brand']?.toString(),
      expMonth: data['expMonth'] is int ? data['expMonth'] : int.tryParse(data['expMonth']?.toString() ?? ''),
      expYear: data['expYear'] is int ? data['expYear'] : int.tryParse(data['expYear']?.toString() ?? ''),
      authorizationCode: data['authorizationCode']?.toString(),
      createdAt: created,
    );
  }

  /// FROM MAP
  factory PaymentDetailsModel.fromMap(Map<String, dynamic> data) {
    DateTime? created;
    if (data['createdAt'] is Timestamp) {
      created = (data['createdAt'] as Timestamp).toDate();
    } else if (data['createdAt'] is String) {
      created = DateTime.tryParse(data['createdAt']);
    }

    return PaymentDetailsModel(
      id: data['id'] ?? '',
      method: PaymentMethodModel.fromMap(
        data['method'] is Map<String, dynamic>
            ? data['method']
            : {'type': data['type'] ?? 'mobile_money', 'name': data['name'] ?? 'Mobile Money', 'code': data['network'] ?? 'mtn'},
      ),
      mobileNumber: data['mobileNumber']?.toString(),
      network: data['network']?.toString(),
      accountName: (data['accountName'] ?? data['accountHolderName'])?.toString(),
      last4: data['last4']?.toString(),
      brand: data['brand']?.toString(),
      expMonth: data['expMonth'] is int ? data['expMonth'] : int.tryParse(data['expMonth']?.toString() ?? ''),
      expYear: data['expYear'] is int ? data['expYear'] : int.tryParse(data['expYear']?.toString() ?? ''),
      authorizationCode: data['authorizationCode']?.toString(),
      createdAt: created,
    );
  }
}
