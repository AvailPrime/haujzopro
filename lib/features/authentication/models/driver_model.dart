import 'package:cloud_firestore/cloud_firestore.dart';

class DriverModel {
  final String id;
  String firstName;
  String lastName;
  String email;
  String phoneNumber;
  String profilePicture;
  String vehicleType; // motor, car, van, truck, flatbed, container
  String vehicleModel;
  String licensePlate;
  String licenseNumber; // Driver's License Number for official tracking & verification
  String status; // online, offline, busy
  GeoPoint? currentLocation;
  double rating;
  int completedTrips;

  // Account Type & Business Fields (Individual Driver vs Company / Fleet Operator)
  String accountType; // 'individual' or 'business'
  String companyName;
  String registrationNumber; // Tax ID / Business Reg Number
  String businessAddress;

  // Individual Driver Identity & Commercial License Document Fields (KYC)
  String idDocumentType; // 'National ID' or 'Passport'
  String idDocumentName; // Legal Name on National ID / Passport
  String idDocumentNumber; // Document ID Number (e.g. Ghana Card No. or Passport No.)
  String idDocumentExpiry; // Expiry Date (YYYY-MM-DD)
  String licenseName; // Legal Name on Driving License
  String licenseClass; // e.g. 'Class C - Heavy Rigid', 'Class D - Commercial Goods', 'Class F - Articulated'
  String licenseExpiry; // Expiry Date of Commercial Driving License (YYYY-MM-DD)
  bool kycFormSubmitted;

  // DID / Didit Identity & Business Verification Fields
  String verificationStatus; // 'unverified', 'pending', 'approved', 'declined'
  String verificationType; // 'none', 'kyc', 'kyb'
  String diditRequestId;
  String verifiedAt;
  String rejectionReason;

  // Didit Hosted Session Verification Fields (matching platform implementation)
  String diditSessionId;
  String diditBusinessSessionId;
  String diditStatus; // 'Not Started', 'In Progress', 'Pending Review', 'Approved', 'Declined'
  bool diditVerified;

  // Admin Operations Verification & Approval Fields
  String adminApprovalStatus; // 'pending', 'approved', 'rejected'
  String adminRejectionReason;
  String adminApprovalDate;

  DriverModel({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phoneNumber,
    this.profilePicture = '',
    this.vehicleType = 'truck',
    this.vehicleModel = '',
    this.licensePlate = '',
    this.licenseNumber = '',
    this.status = 'offline',
    this.currentLocation,
    this.rating = 5.0,
    this.completedTrips = 0,
    this.accountType = 'individual',
    this.companyName = '',
    this.registrationNumber = '',
    this.businessAddress = '',
    this.idDocumentType = 'National ID',
    this.idDocumentName = '',
    this.idDocumentNumber = '',
    this.idDocumentExpiry = '',
    this.licenseName = '',
    this.licenseClass = 'Class C - Heavy Goods (Rigid Truck)',
    this.licenseExpiry = '',
    this.kycFormSubmitted = false,
    this.verificationStatus = 'unverified',
    this.verificationType = 'none',
    this.diditRequestId = '',
    this.verifiedAt = '',
    this.rejectionReason = '',
    this.diditSessionId = '',
    this.diditBusinessSessionId = '',
    this.diditStatus = 'Not Started',
    this.diditVerified = false,
    this.adminApprovalStatus = 'pending',
    this.adminRejectionReason = '',
    this.adminApprovalDate = '',
  });

  String get fullName => '$firstName $lastName';

  bool get isBusiness => accountType.toLowerCase() == 'business';

  bool get isVerified =>
      diditVerified ||
      diditStatus.toLowerCase() == 'approved' ||
      verificationStatus.toLowerCase() == 'approved';

  bool get isApprovedByAdmin => adminApprovalStatus.toLowerCase() == 'approved';

  bool get isUnderAdminReview =>
      isVerified && adminApprovalStatus.toLowerCase() == 'pending';

  bool get isAdminRejected => adminApprovalStatus.toLowerCase() == 'rejected';

  /// Driver can only go online and take trips if BOTH Didit identity verification
  /// and Admin operations verification are approved, and license is not expired.
  bool get canWork => isVerified && isApprovedByAdmin && !isLicenseExpired;

  bool get canAcceptJobs => canWork;

  bool get hasSubmittedKycDocs =>
      idDocumentNumber.trim().isNotEmpty && licenseNumber.trim().isNotEmpty;

  bool get isLicenseExpired {
    if (licenseExpiry.trim().isEmpty) return false;
    try {
      final expiry = DateTime.parse(licenseExpiry.trim());
      return expiry.isBefore(DateTime.now());
    } catch (_) {
      return false;
    }
  }

  bool get isIdDocumentExpired {
    if (idDocumentExpiry.trim().isEmpty) return false;
    try {
      final expiry = DateTime.parse(idDocumentExpiry.trim());
      return expiry.isBefore(DateTime.now());
    } catch (_) {
      return false;
    }
  }

  static DriverModel empty() => DriverModel(
        id: '',
        firstName: '',
        lastName: '',
        email: '',
        phoneNumber: '',
        accountType: 'individual',
        companyName: '',
        registrationNumber: '',
        businessAddress: '',
        idDocumentType: 'National ID',
        idDocumentName: '',
        idDocumentNumber: '',
        idDocumentExpiry: '',
        licenseName: '',
        licenseClass: 'Class C - Heavy Goods (Rigid Truck)',
        licenseExpiry: '',
        kycFormSubmitted: false,
        verificationStatus: 'unverified',
        verificationType: 'none',
        diditRequestId: '',
        verifiedAt: '',
        rejectionReason: '',
        diditSessionId: '',
        diditBusinessSessionId: '',
        diditStatus: 'Not Started',
        diditVerified: false,
        adminApprovalStatus: 'pending',
        adminRejectionReason: '',
        adminApprovalDate: '',
      );

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'firstName': firstName,
      'lastName': lastName,
      'email': email,
      'phoneNumber': phoneNumber,
      'profilePicture': profilePicture,
      'vehicleType': vehicleType,
      'vehicleModel': vehicleModel,
      'licensePlate': licensePlate,
      'licenseNumber': licenseNumber,
      'status': status,
      'currentLocation': currentLocation,
      'rating': rating,
      'completedTrips': completedTrips,
      'role': isBusiness ? 'business_driver' : 'driver',
      'accountType': accountType,
      'companyName': companyName,
      'registrationNumber': registrationNumber,
      'businessAddress': businessAddress,
      'idDocumentType': idDocumentType,
      'idDocumentName': idDocumentName,
      'idDocumentNumber': idDocumentNumber,
      'idDocumentExpiry': idDocumentExpiry,
      'licenseName': licenseName,
      'licenseClass': licenseClass,
      'licenseExpiry': licenseExpiry,
      'kycFormSubmitted': kycFormSubmitted,
      'verificationStatus': verificationStatus,
      'verificationType': verificationType,
      'diditRequestId': diditRequestId,
      'verifiedAt': verifiedAt,
      'rejectionReason': rejectionReason,
      'diditSessionId': diditSessionId,
      'diditBusinessSessionId': diditBusinessSessionId,
      'diditStatus': diditStatus,
      'diditVerified': diditVerified,
      'adminApprovalStatus': adminApprovalStatus,
      'adminRejectionReason': adminRejectionReason,
      'adminApprovalDate': adminApprovalDate,
    };
  }

  factory DriverModel.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> document) {
    if (document.data() != null) {
      final data = document.data()!;
      return DriverModel(
        id: document.id,
        firstName: data['firstName'] ?? '',
        lastName: data['lastName'] ?? '',
        email: data['email'] ?? '',
        phoneNumber: data['phoneNumber'] ?? '',
        profilePicture: (data['profilePicture'] ?? data['ProfilePicture'] ?? '').toString(),
        vehicleType: data['vehicleType'] ?? 'truck',
        vehicleModel: data['vehicleModel'] ?? '',
        licensePlate: data['licensePlate'] ?? '',
        licenseNumber: data['licenseNumber'] ?? data['driverLicense'] ?? data['license_number'] ?? '',
        status: data['status'] ?? 'offline',
        currentLocation: data['currentLocation'] as GeoPoint?,
        rating: (data['rating'] ?? 5.0).toDouble(),
        completedTrips: (data['completedTrips'] ?? 0).toInt(),
        accountType: data['accountType'] ?? 'individual',
        companyName: data['companyName'] ?? '',
        registrationNumber: data['registrationNumber'] ?? '',
        businessAddress: data['businessAddress'] ?? '',
        idDocumentType: data['idDocumentType'] ?? 'National ID',
        idDocumentName: data['idDocumentName'] ?? '',
        idDocumentNumber: data['idDocumentNumber'] ?? '',
        idDocumentExpiry: data['idDocumentExpiry'] ?? '',
        licenseName: data['licenseName'] ?? '',
        licenseClass: data['licenseClass'] ?? 'Class C - Heavy Goods (Rigid Truck)',
        licenseExpiry: data['licenseExpiry'] ?? '',
        kycFormSubmitted: data['kycFormSubmitted'] ?? false,
        verificationStatus: data['verificationStatus'] ?? 'unverified',
        verificationType: data['verificationType'] ?? 'none',
        diditRequestId: data['diditRequestId'] ?? '',
        verifiedAt: data['verifiedAt'] ?? '',
        rejectionReason: data['rejectionReason'] ?? '',
        diditSessionId: data['diditSessionId'] ?? '',
        diditBusinessSessionId: data['diditBusinessSessionId'] ?? '',
        diditStatus: data['diditStatus'] ?? 'Not Started',
        diditVerified: data['diditVerified'] ?? false,
        adminApprovalStatus: data['adminApprovalStatus'] ??
            (data['adminApproved'] == true ? 'approved' : 'pending'),
        adminRejectionReason: data['adminRejectionReason'] ?? '',
        adminApprovalDate: data['adminApprovalDate'] ?? data['adminApprovedAt'] ?? '',
      );
    } else {
      return DriverModel.empty();
    }
  }
}
