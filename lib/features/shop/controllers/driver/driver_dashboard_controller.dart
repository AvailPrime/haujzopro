import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:iconsax/iconsax.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../data/repositories/authentication/authentication_repository.dart';
import '../../../../data/repositories/bookings/booking_repository.dart';
import '../../../../data/services/driver_preferences_service.dart';
import '../../../../data/services/geofence_config_service.dart';
import '../../../../data/services/notification_service.dart';
import '../../../../data/services/routing/route_models.dart';
import '../../../../data/services/routing/web_road_routing_helper.dart';
import '../../../../utils/constants/api_constants.dart';
import '../../../../utils/formatters/formatter.dart';
import '../../../../commons/widgets/loader/loaders.dart';
import '../active_jobs_controller.dart';
import '../driver_earnings_controller.dart';
import '../fleet/fleet_controller.dart';
import '../../models/booking_model.dart';
import '../../models/fleet_truck_model.dart';
import '../../screens/active_jobs/active_job_detail_screen.dart';
import '../../screens/chat/trip_chat_screen.dart';
import '../../screens/driver_dashboard/driver_navigation_menu.dart';
import '../../screens/fleet/fleet_job_assignment_sheet.dart';
import '../../../personalization/screens/verification/didit_verification_screen.dart';
import '../../../../utils/constants/colors.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../authentication/models/driver_model.dart';

export '../../../../data/services/routing/route_models.dart';

class DriverDashboardController extends GetxController {
  static DriverDashboardController get instance => Get.find();

  // Observables
  final RxBool isOnline = false.obs;
  final RxBool isTrafficEnabled = false.obs;
  final Rx<LatLng?> currentPosition = Rx<LatLng?>(null);
  final CameraPosition initialCameraPosition = const CameraPosition(
    target: LatLng(5.6037, -0.1870),
    zoom: 14.0,
  );
  final RxSet<Marker> markers = <Marker>{}.obs;
  final RxList<BookingModel> availableBookings = <BookingModel>[].obs;
  final RxBool isLoadingAvailableBookings = false.obs;
  final RxString availableBookingsError = ''.obs;
  final RxList<BookingModel> activeTasks = <BookingModel>[].obs;
  final RxSet<Polyline> polylines = <Polyline>{}.obs;
  final Rx<BookingModel?> selectedBooking = Rx<BookingModel?>(null);
  final RxBool isDispatchPanelCollapsed = false.obs;

  void toggleDispatchPanel() {
    isDispatchPanelCollapsed.value = !isDispatchPanelCollapsed.value;
  }
  final RxBool isFetchingRoute = false.obs;
  DateTime? _lastSelectionTime;
  final RxString routeDistance = ''.obs;
  final RxString routeDuration = ''.obs;

  // Real Google Maps Traffic & Alternative Route Observables
  final RxString trafficCondition = 'Smooth Traffic Flow'.obs;
  final RxInt selectedRouteOption = 0.obs;
  final RxList<RealRouteResult> realRouteResults = <RealRouteResult>[].obs;

  // In-App 3D Voice Navigation Observables
  final RxBool isNavigating = false.obs;
  final RxBool isMuted = false.obs;
  final RxString currentInstruction = ''.obs;
  final RxString nextManeuverDistance = ''.obs;
  final RxString nextUpcomingInstruction = ''.obs;
  final Rx<IconData> nextManeuverIcon = Rx<IconData>(Iconsax.location);
  final RxInt activeNavStepIndex = 0.obs;
  int _lastAnnouncedStepIndex = -1;
  final FlutterTts flutterTts = FlutterTts();
  String _lastSpokenInstruction = '';

  BitmapDescriptor? customJobMarkerIcon;
  BitmapDescriptor? customPickupMarkerIcon;
  BitmapDescriptor? customDropoffMarkerIcon;
  BitmapDescriptor? customDriverMarkerIcon;
  final RxDouble currentBearing = 0.0.obs;
  final RxDouble currentSpeedKmh = 0.0.obs;
  final RxDouble currentZoomLevel = 14.0.obs;
  final RxBool isCameraLockedToDriver = true.obs;
  LatLng? _lastPolylineUpdatePos;
  DateTime _lastCameraAnimTime = DateTime.now();
  DateTime _lastFirestoreUpdateTime = DateTime.now();
  List<LatLng> _lastApproachRoutePoints = [];
  final Map<String, List<LatLng>> _lastApproachRoutePointsByBookingId = {};
  final Map<String, List<NavigationStep>> _lastApproachNavStepsByBookingId = {};
  bool _isRerouting = false;
  DateTime? _lastRerouteTime;
  Timer? _dashboardAnimTimer;

  // In-memory route cache for ultra-fast instantaneous route rendering
  final Map<String, List<LatLng>> _routeCache = {};

  // Controllers & Subscriptions
  GoogleMapController? mapController;
  StreamSubscription<Position>? positionStream;
  StreamSubscription<List<BookingModel>>? bookingsSubscription;
  StreamSubscription<List<BookingModel>>? activeTasksSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _driverDocSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _driverFallbackDocSubscription;
  StreamSubscription<DatabaseEvent>? _fleetLiveSubscription;
  StreamSubscription<User?>? _authSubscription;
  String? _listeningFleetCompanyId;
  String? _clearedBusinessTelemetryUid;

  // Live Fleet Trucks Telemetry (for Business Owner multi-truck map view)
  final RxMap<String, Map<String, dynamic>> liveFleetTrucks = <String, Map<String, dynamic>>{}.obs;

  bool get isBusinessAccount {
    final storage = GetStorage();
    if (storage.read('is_company_driver') == true) return false;
    final driver = currentDriver.value;
    if (driver != null) return driver.isBusiness;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isNotEmpty && storage.read('cached_account_uid') == uid) {
      return (storage.read('cached_account_type') ?? '').toString().toLowerCase() == 'business';
    }
    return false;
  }

  int get onlineFleetTruckCount => liveFleetTrucks.length;

  // Driver Profile & Verification Observable
  final Rx<DriverModel?> currentDriver = Rx<DriverModel?>(null);
  DriverModel? _latestUsersDriver;
  DriverModel? _latestDriversDriver;

  // Real-time New Dispatch Detection Sets
  final Set<String> _knownAvailableBookingIds = {};
  bool _hasInitialAvailableSnapshot = false;
  final Set<String> _knownActiveTaskIds = {};
  bool _hasInitialActiveSnapshot = false;

  @override
  void onInit() {
    super.onInit();
    final prefs = DriverPreferencesService.instance;
    isMuted.value = !prefs.voiceGuidance.value;
    isTrafficEnabled.value = prefs.trafficOverlay.value;
    _initTts();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null && user.uid.isNotEmpty) {
        if (_driverDocSubscription == null && _driverFallbackDocSubscription == null) {
          _startDriverStream();
        }
        checkInitialDriverStatus();
        fetchActiveTasks();
        if (isOnline.value && bookingsSubscription == null) {
          fetchAvailableBookings();
        }
      } else if (GetStorage().read('is_company_driver') != true) {
        _stopFleetLiveStream();
        stopFetchingBookings();
      }
    });
    _startDriverStream();
    loadCustomMarkerIcons();
    checkLocationPermission();
    fetchAvailableBookings();
    fetchActiveTasks();
    checkInitialDriverStatus();
  }

  @override
  void onClose() {
    positionStream?.cancel();
    bookingsSubscription?.cancel();
    activeTasksSubscription?.cancel();
    _driverDocSubscription?.cancel();
    _driverFallbackDocSubscription?.cancel();
    _stopFleetLiveStream();
    _authSubscription?.cancel();
    try {
      flutterTts.stop();
    } catch (_) {}
    super.onClose();
  }

  /// Completely reinitializes the controller data and streams when a driver logs in or switches mode
  void reinitializeForCurrentUser() {
    // 1. Cancel previous streams
    bookingsSubscription?.cancel();
    bookingsSubscription = null;
    activeTasksSubscription?.cancel();
    activeTasksSubscription = null;
    _driverDocSubscription?.cancel();
    _driverDocSubscription = null;
    _driverFallbackDocSubscription?.cancel();
    _driverFallbackDocSubscription = null;
    _latestUsersDriver = null;
    _latestDriversDriver = null;

    // 2. Clear state
    availableBookings.clear();
    activeTasks.clear();
    selectedBooking.value = null;
    markers.clear();
    polylines.clear();
    realRouteResults.clear();
    isNavigating.value = false;
    try {
      flutterTts.stop();
    } catch (_) {}

    final isCompanyDriver = GetStorage().read('is_company_driver') == true;

    // 3. Restart relevant streams
    _startDriverStream();
    if (!isCompanyDriver) {
      fetchAvailableBookings();
    }
    fetchActiveTasks();
    checkInitialDriverStatus();
    updateMarkersWithBookings();
  }

  /// Resets controller state on logout
  void resetOnLogout() {
    bookingsSubscription?.cancel();
    bookingsSubscription = null;
    activeTasksSubscription?.cancel();
    activeTasksSubscription = null;
    _driverDocSubscription?.cancel();
    _driverDocSubscription = null;
    _driverFallbackDocSubscription?.cancel();
    _driverFallbackDocSubscription = null;
    _stopFleetLiveStream();
    _latestUsersDriver = null;
    _latestDriversDriver = null;
    availableBookings.clear();
    isLoadingAvailableBookings.value = false;
    availableBookingsError.value = '';
    activeTasks.clear();
    selectedBooking.value = null;
    markers.clear();
    polylines.clear();
    realRouteResults.clear();
    isNavigating.value = false;
    currentDriver.value = null;
    _clearedBusinessTelemetryUid = null;
    try {
      flutterTts.stop();
    } catch (_) {}
  }

  void _stopFleetLiveStream() {
    _fleetLiveSubscription?.cancel();
    _fleetLiveSubscription = null;
    _listeningFleetCompanyId = null;
    liveFleetTrucks.clear();
  }

  void _startFleetLiveStream(String companyId) {
    final cleanCompanyId = companyId.trim();
    if (cleanCompanyId.isEmpty) return;
    if (_listeningFleetCompanyId == cleanCompanyId && _fleetLiveSubscription != null) return;

    _stopFleetLiveStream();
    _listeningFleetCompanyId = cleanCompanyId;

    // Ensure the fleet owner's office phone/PC never remains as a stale single truck marker
    try {
      AuthenticationRepository.instance.clearBusinessOwnerOfficeTelemetry();
    } catch (_) {}

    try {
      final ref = FirebaseDatabase.instance.ref('fleet_live/$cleanCompanyId');
      _fleetLiveSubscription = ref.onValue.listen(
        (event) {
          final raw = event.snapshot.value;
          final Map<String, Map<String, dynamic>> parsed = {};
          final int nowMs = DateTime.now().millisecondsSinceEpoch;

          if (raw is Map) {
            raw.forEach((key, value) {
              if (value is Map) {
                final map = Map<String, dynamic>.from(value);
                final double? lat = (map['lat'] as num?)?.toDouble();
                final double? lng = (map['lng'] as num?)?.toDouble();
                final bool onlineFlag = map['isOnline'] != false &&
                    (map['status']?.toString().toLowerCase() ?? 'online') != 'offline';
                final int updatedAtMs = (map['updatedAt'] as num?)?.toInt() ?? 0;
                final String activeBookingId = (map['activeBookingId'] ?? '').toString().trim();
                final bool hasActiveTask = activeBookingId.isNotEmpty &&
                    activeTasks.any((t) => t.id == activeBookingId);
                final bool isFresh = updatedAtMs == 0 || (nowMs - updatedAtMs) <= 30 * 60 * 1000;

                if (lat != null && lng != null && lat != 0 && lng != 0 && onlineFlag && (isFresh || hasActiveTask)) {
                  parsed[key.toString()] = map;
                }
              }
            });
          }

          liveFleetTrucks.assignAll(parsed);
          updateMarkersWithBookings();
        },
        onError: (e) {
          if (kDebugMode) {
            debugPrint('[FLEET LIVE STREAM ERROR] $e');
          }
        },
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[FLEET LIVE STREAM INIT ERROR] $e');
      }
    }
  }

  /// Fit the Business Owner map camera to show all live fleet trucks
  Future<void> fitCameraToFleetTrucks() async {
    if (mapController == null) return;
    final points = <LatLng>[];
    for (final data in liveFleetTrucks.values) {
      final lat = (data['lat'] as num?)?.toDouble();
      final lng = (data['lng'] as num?)?.toDouble();
      if (lat != null && lng != null && lat != 0 && lng != 0) {
        points.add(LatLng(lat, lng));
      }
    }

    if (points.isEmpty) {
      Get.snackbar(
        'No Live Trucks Yet',
        'Your fleet trucks will appear on the map as soon as your drivers go On Duty.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: const Color(0xFF0F172A),
        colorText: Colors.white,
        duration: const Duration(seconds: 3),
      );
      return;
    }

    try {
      if (points.length == 1) {
        await _safeAnimateCamera(CameraUpdate.newLatLngZoom(points.first, 15.0));
        return;
      }

      double minLat = points.first.latitude;
      double maxLat = points.first.latitude;
      double minLng = points.first.longitude;
      double maxLng = points.first.longitude;
      for (final p in points) {
        if (p.latitude < minLat) minLat = p.latitude;
        if (p.latitude > maxLat) maxLat = p.latitude;
        if (p.longitude < minLng) minLng = p.longitude;
        if (p.longitude > maxLng) maxLng = p.longitude;
      }
      final bounds = LatLngBounds(
        southwest: LatLng(minLat, minLng),
        northeast: LatLng(maxLat, maxLng),
      );
      await _safeAnimateCamera(CameraUpdate.newLatLngBounds(bounds, 80));
    } catch (_) {}
  }

  /// Show live truck details & quick actions when a Business Owner taps a fleet truck marker
  void showFleetTruckDetailsSheet(String truckKey, Map<String, dynamic> liveData) {
    DriverPreferencesService.instance.triggerHaptic(selection: true);

    FleetTruckModel? fleetTruck;
    if (Get.isRegistered<FleetController>()) {
      fleetTruck = FleetController.instance.trucks.firstWhereOrNull((t) => t.id == truckKey);
    }

    final String activeBookingId = (liveData['activeBookingId'] ?? '').toString().trim();
    final String driverId = (liveData['driverId'] ?? '').toString().trim();
    final BookingModel? assignedTrip = activeTasks.firstWhereOrNull((b) =>
        (activeBookingId.isNotEmpty && b.id == activeBookingId) ||
        (b.assignedTruckId != null && b.assignedTruckId == truckKey) ||
        (driverId.isNotEmpty && b.assignedDriverId == driverId));

    final String plate = (liveData['licensePlate']?.toString().trim().isNotEmpty == true)
        ? liveData['licensePlate'].toString().trim()
        : (fleetTruck?.licensePlate ?? 'N/A');
    final String truckName = (liveData['truckName']?.toString().trim().isNotEmpty == true)
        ? liveData['truckName'].toString().trim()
        : (fleetTruck?.truckName ?? 'Fleet Truck');
    final String truckType = (liveData['truckType']?.toString().trim().isNotEmpty == true)
        ? liveData['truckType'].toString().trim()
        : (fleetTruck?.truckType ?? 'truck');
    final String driverName = (liveData['driverName']?.toString().trim().isNotEmpty == true)
        ? liveData['driverName'].toString().trim()
        : (fleetTruck?.assignedDriverName ?? assignedTrip?.driverName ?? 'Company Driver');
    final String driverPhone = fleetTruck?.assignedDriverPhone ?? assignedTrip?.driverPhone ?? '';
    final double speedKmh = (liveData['speed'] as num?)?.toDouble() ?? 0.0;
    final bool isOnTrip = assignedTrip != null ||
        (liveData['status']?.toString().toLowerCase() == 'busy') ||
        activeBookingId.isNotEmpty;

    Get.bottomSheet(
      Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: BoxDecoration(
          color: Get.isDarkMode ? const Color(0xFF0F172A) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: (isOnTrip ? Colors.blue : const Color(0xFF10B981)).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Iconsax.truck_fast,
                      color: isOnTrip ? Colors.blue : const Color(0xFF10B981),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          truckName,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$plate • ${truckType.toUpperCase()}',
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: (isOnTrip ? Colors.blue : const Color(0xFF10B981)).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isOnTrip ? 'ON TRIP' : 'AVAILABLE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isOnTrip ? Colors.blue : const Color(0xFF10B981),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Get.isDarkMode ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(Iconsax.user, size: 18, color: AvailColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            driverName,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                          ),
                          Text(
                            speedKmh >= 2.0
                                ? 'Moving • ${speedKmh.toStringAsFixed(0)} km/h'
                                : 'Online • Stationary / Idle',
                            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
                          ),
                        ],
                      ),
                    ),
                    if (driverPhone.isNotEmpty)
                      IconButton(
                        icon: const Icon(Iconsax.call, color: Colors.green),
                        tooltip: 'Call Driver',
                        onPressed: () => makePhoneCall(driverPhone),
                      ),
                  ],
                ),
              ),
              if (assignedTrip != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.blue.withValues(alpha: 0.25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Active Cargo • #${assignedTrip.bookingId.isNotEmpty ? assignedTrip.bookingId : assignedTrip.id.substring(0, 8).toUpperCase()}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                          color: Colors.blue,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${assignedTrip.pickupAddress} → ${assignedTrip.dropoffAddress}',
                        style: const TextStyle(fontSize: 12),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Get.back();
                      Get.to(() => ActiveJobDetailScreen(booking: assignedTrip));
                    },
                    icon: const Icon(Iconsax.routing, size: 18),
                    label: const Text('Track Live Trip'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AvailColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      isScrollControlled: true,
    );
  }

  void _applyMergedDriverSnapshot() {
    final usersDoc = _latestUsersDriver;
    final driversDoc = _latestDriversDriver;
    final effective = (usersDoc != null && usersDoc.canWork)
        ? usersDoc
        : ((driversDoc != null && driversDoc.canWork)
            ? driversDoc
            : (usersDoc ?? driversDoc));
    if (effective == null) return;

    currentDriver.value = effective;
    currentDriver.refresh();

    final storage = GetStorage();
    final isCompanyDriver = storage.read('is_company_driver') == true;
    if (!isCompanyDriver && effective.id.isNotEmpty) {
      storage.write('cached_account_uid', effective.id);
      storage.write('cached_account_type', effective.isBusiness ? 'business' : 'individual');
    }

    final isBusinessOwner = effective.isBusiness && !isCompanyDriver;
    if (isBusinessOwner) {
      stopLocationUpdates();
      _startFleetLiveStream(effective.id);
      if (_clearedBusinessTelemetryUid != effective.id) {
        _clearedBusinessTelemetryUid = effective.id;
        try {
          Get.find<AuthenticationRepository>().clearBusinessOwnerOfficeTelemetry();
        } catch (_) {}
      }
    }

    // If driver loses canWork permissions, immediately enforce offline state & clear jobs
    if (!effective.canWork) {
      if (isOnline.value) {
        isOnline.value = false;
        stopFetchingBookings();
        try {
          final authRepo = Get.find<AuthenticationRepository>();
          authRepo.updateDriverStatus('offline', isBusinessOwner: effective.isBusiness);
        } catch (_) {}
      }
      availableBookings.clear();
      updateMarkersWithBookings();
    } else if (isBusinessOwner) {
      // Corporate Fleet Accounts are always-on dispatch consoles (no manual Online/Offline toggle required)
      if (!isOnline.value) {
        isOnline.value = true;
      }
      if (bookingsSubscription == null) {
        fetchAvailableBookings();
      }
    } else if (isOnline.value && bookingsSubscription == null) {
      fetchAvailableBookings();
    }
  }

  void _startDriverStream() {
    final isCompanyDriver = GetStorage().read('is_company_driver') == true;
    if (isCompanyDriver) {
      final companyId = (GetStorage().read('company_id') ?? '').toString();
      final driverDocId = (GetStorage().read('company_driver_id') ?? '').toString();
      if (companyId.isNotEmpty && driverDocId.isNotEmpty) {
        _driverDocSubscription?.cancel();
        _driverFallbackDocSubscription?.cancel();
        _driverFallbackDocSubscription = null;
        _driverDocSubscription = FirebaseFirestore.instance
            .collection('drivers')
            .doc(companyId)
            .collection('fleet_drivers')
            .doc(driverDocId)
            .snapshots()
            .listen((snapshot) async {
          if (snapshot.exists && snapshot.data() != null) {
            final data = snapshot.data()!;
            final currentBookingId = (data['currentBookingId'] ?? '').toString();
            final assignedTruckId = (data['assignedTruckId'] ?? '').toString();
            final assignedTruckPlate = (data['assignedTruckPlate'] ?? '').toString();
            final driverName = (data['fullName'] ?? data['name'] ?? '').toString();
            final fleetStatus = (data['status'] ?? 'available').toString().toLowerCase().trim();

            final storage = GetStorage();
            if (currentBookingId.isNotEmpty) {
              storage.write('company_driver_current_booking_id', currentBookingId);
            } else {
              storage.remove('company_driver_current_booking_id');
            }
            if (assignedTruckId.isNotEmpty) {
              final prevTruckId = (storage.read('company_driver_truck_id') ?? '').toString();
              storage.write('company_driver_truck_id', assignedTruckId);
              if (prevTruckId != assignedTruckId ||
                  (storage.read('company_driver_truck_name') ?? '').toString().isEmpty) {
                try {
                  final tSnap = await FirebaseFirestore.instance
                      .collection('drivers')
                      .doc(companyId)
                      .collection('trucks')
                      .doc(assignedTruckId)
                      .get();
                  if (tSnap.exists && tSnap.data() != null) {
                    final tData = tSnap.data()!;
                    final tName = (tData['truckName'] ?? tData['truckModel'] ?? '').toString().trim();
                    final tType = (tData['truckType'] ?? '').toString().trim();
                    if (tName.isNotEmpty) storage.write('company_driver_truck_name', tName);
                    if (tType.isNotEmpty) storage.write('company_driver_truck_type', tType);
                  }
                } catch (_) {}
              }
            }
            if (assignedTruckPlate.isNotEmpty) storage.write('company_driver_truck_plate', assignedTruckPlate);
            if (driverName.isNotEmpty) storage.write('company_driver_name', driverName);
            storage.write('company_driver_duty_status', fleetStatus);

            // Sync duty status reactively (available/on_trip => On Duty, off_duty => Off Duty)
            final shouldBeOnline = fleetStatus != 'off_duty' &&
                fleetStatus != 'suspended' &&
                fleetStatus != 'blocked' &&
                fleetStatus != 'disabled';
            if (shouldBeOnline != isOnline.value) {
              isOnline.value = shouldBeOnline;
              if (shouldBeOnline) {
                startLocationUpdates();
              } else if (activeTasks.isEmpty && currentBookingId.isEmpty) {
                stopLocationUpdates();
                try {
                  AuthenticationRepository.instance.clearCompanyDriverLiveTelemetry();
                } catch (_) {}
              }
            }

            // Re-fetch active tasks so the dashboard map and sheet update immediately
            fetchActiveTasks();
          }
        });
      }
      return;
    }

    final uid = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      _driverDocSubscription?.cancel();
      _driverDocSubscription = FirebaseFirestore.instance
          .collection('Users')
          .doc(uid)
          .snapshots()
          .listen((snapshot) {
        if (snapshot.exists && snapshot.data() != null) {
          _latestUsersDriver = DriverModel.fromSnapshot(snapshot);
          _applyMergedDriverSnapshot();
        }
      });

      _driverFallbackDocSubscription?.cancel();
      _driverFallbackDocSubscription = FirebaseFirestore.instance
          .collection('drivers')
          .doc(uid)
          .snapshots()
          .listen((snapshot) {
        if (snapshot.exists && snapshot.data() != null) {
          _latestDriversDriver = DriverModel.fromSnapshot(snapshot);
          _applyMergedDriverSnapshot();
        }
      });
    }
  }

  void _initTts() async {
    try {
      await flutterTts.setLanguage('en-US');
      await flutterTts.setSpeechRate(0.48);
      await flutterTts.setVolume(1.0);
      await flutterTts.setPitch(1.0);
    } catch (e) {
      if (kDebugMode) {
        print('TTS Init Note: Rebuild app if native plugin requires registration ($e)');
      }
    }
  }

  Future<void> speakInstruction(String text) async {
    if (isMuted.value || text.isEmpty || text == _lastSpokenInstruction) return;
    _lastSpokenInstruction = text;
    try {
      await flutterTts.stop();
      await flutterTts.speak(text);
    } catch (e) {
      if (kDebugMode) {
        print('TTS Speak Note: $e');
      }
    }
  }

  void toggleMute() {
    final nextMuted = !isMuted.value;
    isMuted.value = nextMuted;
    DriverPreferencesService.instance.triggerHaptic(selection: true);
    DriverPreferencesService.instance.setVoiceGuidance(!nextMuted);
    if (!nextMuted) {
      speakInstruction('Voice navigation enabled');
    }
  }

  /// Fetch REAL Google Directions API results with departure_time=now & step-by-step traffic segments
  Future<List<RealRouteResult>> fetchRealGoogleDirectionsWithTraffic({
    required LatLng origin,
    required LatLng destination,
    List<LatLng> waypoints = const [],
    bool includeAlternatives = true,
  }) async {
    // On Flutter Web, direct HTTP calls to maps.googleapis.com fail browser CORS.
    // Query the loaded Google Maps JS SDK (`google.maps.DirectionsService`) directly in the browser,
    // and fall back to CORS-friendly OSRM driving roads before ever synthesizing an offline curve.
    if (kIsWeb) {
      final webJsRoutes = await WebRoadRoutingHelper.fetchWebJsRealRoutes(
        origin: origin,
        destination: destination,
        waypoints: waypoints,
      );
      if (webJsRoutes.isNotEmpty) {
        return webJsRoutes;
      }

      final osrmRoutes = await WebRoadRoutingHelper.fetchOsrmRealRoutes(
        origin: origin,
        destination: destination,
        waypoints: waypoints,
      );
      if (osrmRoutes.isNotEmpty) {
        return osrmRoutes;
      }

      return WebRoadRoutingHelper.buildOfflineCurvedRealRoutes(
        origin: origin,
        destination: destination,
        waypoints: waypoints,
      );
    }

    final sb = StringBuffer('https://maps.googleapis.com/maps/api/directions/json?');
    sb.write('origin=${origin.latitude},${origin.longitude}');
    sb.write('&destination=${destination.latitude},${destination.longitude}');
    sb.write('&mode=driving');
    sb.write('&departure_time=now&traffic_model=best_guess');
    if (includeAlternatives && waypoints.isEmpty) {
      sb.write('&alternatives=true');
    }
    if (waypoints.isNotEmpty) {
      sb.write('&waypoints=optimize:false|');
      for (int i = 0; i < waypoints.length; i++) {
        sb.write('${waypoints[i].latitude},${waypoints[i].longitude}');
        if (i < waypoints.length - 1) sb.write('|');
      }
    }
    sb.write('&key=${APIConstants.googleMapsAPIKey}');

    final url = Uri.parse(sb.toString());

    try {
      final response = await http.get(url).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'OK' && data['routes'] != null) {
          final List<RealRouteResult> results = [];
          final PolylinePoints polylinePoints = PolylinePoints();

          for (var routeData in data['routes']) {
            final summary = routeData['summary'] as String? ?? '';
            final encodedPoints = routeData['overview_polyline']['points'] as String;
            final decodedPoints = polylinePoints.decodePolyline(encodedPoints);
            final latLngs = decodedPoints.map((p) => LatLng(p.latitude, p.longitude)).toList();

            int totalDistanceMeters = 0;
            int totalNormalDurationSeconds = 0;
            int totalTrafficDurationSeconds = 0;
            int totalDelaySeconds = 0;

            final List<RouteStepSegment> segments = [];
            final List<LatLng> fullDetailedPoints = [];
            final List<NavigationStep> navSteps = [];

            final legs = routeData['legs'] as List? ?? [];
            for (var leg in legs) {
              final distVal = leg['distance']?['value'] as int? ?? 0;
              final durVal = leg['duration']?['value'] as int? ?? 0;
              int durTrafficVal = durVal;
              if (leg['duration_in_traffic'] != null) {
                durTrafficVal = leg['duration_in_traffic']?['value'] as int? ?? durVal;
              }

              totalDistanceMeters += distVal;
              totalNormalDurationSeconds += durVal;
              totalTrafficDurationSeconds += durTrafficVal;
              final legDelay = (durTrafficVal - durVal).clamp(0, 7200);
              totalDelaySeconds += legDelay;

              if (leg['steps'] != null) {
                for (var step in leg['steps']) {
                  final rawHtml = step['html_instructions'] as String? ?? '';
                  final cleanText = _cleanHtmlInstruction(rawHtml);
                  final rawManeuver = step['maneuver'] as String? ?? '';
                  final stepDistVal = step['distance']?['value'] as int? ?? 0;
                  final stepDistTxt = step['distance']?['text'] as String? ?? '';
                  final stepDurVal = step['duration']?['value'] as int? ?? 0;

                  final startLat = (step['start_location']?['lat'] as num?)?.toDouble() ?? 0.0;
                  final startLng = (step['start_location']?['lng'] as num?)?.toDouble() ?? 0.0;
                  final endLat = (step['end_location']?['lat'] as num?)?.toDouble() ?? 0.0;
                  final endLng = (step['end_location']?['lng'] as num?)?.toDouble() ?? 0.0;

                  final stepPolyline = step['polyline']?['points'] as String? ?? '';
                  final stepPoints = polylinePoints
                      .decodePolyline(stepPolyline)
                      .map((p) => LatLng(p.latitude, p.longitude))
                      .toList();

                  if (cleanText.isNotEmpty) {
                    navSteps.add(
                      NavigationStep(
                        instruction: cleanText,
                        rawManeuver: rawManeuver,
                        icon: _getManeuverIcon(rawManeuver, rawHtml),
                        distanceMeters: stepDistVal,
                        distanceText: stepDistTxt,
                        durationSeconds: stepDurVal,
                        startLocation: LatLng(startLat, startLng),
                        endLocation: LatLng(endLat, endLng),
                        stepPoints: stepPoints,
                      ),
                    );
                  }

                  if (stepPoints.length >= 2) {
                    for (final pt in stepPoints) {
                      if (fullDetailedPoints.isEmpty ||
                          (fullDetailedPoints.last.latitude - pt.latitude).abs() > 0.000005 ||
                          (fullDetailedPoints.last.longitude - pt.longitude).abs() > 0.000005) {
                        fullDetailedPoints.add(pt);
                      }
                    }
                    int stepDist = step['distance']['value'] as int? ?? 0;
                    int stepDur = step['duration']['value'] as int? ?? 1;
                    double speedKmh = (stepDist / (stepDur > 0 ? stepDur : 1)) * 3.6;

                    int stepTrafficDur = stepDur;
                    if (step['duration_in_traffic'] != null) {
                      stepTrafficDur = step['duration_in_traffic']['value'] as int? ?? stepDur;
                    }

                    int stepDelay = (stepTrafficDur - stepDur).clamp(0, 3600);
                    double speedRatio = stepDur > 0 ? (stepTrafficDur / stepDur) : 1.0;

                    Color segmentColor;
                    if ((speedRatio >= 1.7 || (speedKmh < 18 && stepDist > 60)) && legDelay > 120) {
                      segmentColor = const Color(0xFFEF4444); // Crimson Red Traffic Bottleneck
                    } else if ((speedRatio >= 1.3 || (speedKmh < 30 && stepDist > 60)) && legDelay > 60) {
                      segmentColor = const Color(0xFFF5AB02); // Amber Yellow Moderate Slowdown
                    } else {
                      segmentColor = const Color(0xFF10B981); // Emerald Green Default (Normal Clear Road)
                    }

                    segments.add(
                      RouteStepSegment(
                        points: stepPoints,
                        color: segmentColor,
                        delaySeconds: stepDelay,
                      ),
                    );
                  }
                }
              }
            }

            final List<LatLng> routePoints = fullDetailedPoints.length >= 2 ? fullDetailedPoints : latLngs;

            // Strictly verify that candidate route physically passes through all intermediate stops
            if (waypoints.isNotEmpty &&
                !WebRoadRoutingHelper.routeTraversesAllWaypoints(routePoints, waypoints)) {
              continue;
            }

            // Keep route strictly on the road network
            WebRoadRoutingHelper.snapEndpoints(routePoints, origin, destination, segments);

            if (segments.isEmpty && routePoints.length >= 2) {
              segments.add(RouteStepSegment(
                points: routePoints,
                color: const Color(0xFF10B981), // Emerald Green Default
                delaySeconds: totalDelaySeconds,
              ));
            }

            final LatLng midpoint = routePoints.isNotEmpty ? routePoints[routePoints.length ~/ 2] : destination;
            final double distKm = totalDistanceMeters / 1000.0;
            final String distText = '${distKm.toStringAsFixed(1)} km';
            final int normalMins = (totalNormalDurationSeconds / 60).round();
            final int trafficMins = (totalTrafficDurationSeconds / 60).round();
            final String durTrafficText = WebRoadRoutingHelper.formatDuration(trafficMins);
            final String durText = WebRoadRoutingHelper.formatDuration(normalMins);

            String trafficStatus;
            Color trafficColor;

            if (totalDelaySeconds < 60) {
              trafficStatus = 'Smooth Traffic Flow';
              trafficColor = const Color(0xFF10B981); // Emerald Green
            } else if (totalDelaySeconds <= 300) {
              final mins = (totalDelaySeconds / 60).round();
              trafficStatus = 'Low Traffic (+$mins min delay)';
              trafficColor = const Color(0xFFF5AB02); // Amber Yellow
            } else {
              final mins = (totalDelaySeconds / 60).round();
              trafficStatus = 'Heavy Traffic (+$mins min delay)';
              trafficColor = const Color(0xFFEF4444); // Crimson Red
            }

            results.add(
              RealRouteResult(
                points: routePoints,
                stepSegments: segments,
                navSteps: navSteps,
                midpoint: midpoint,
                distanceText: distText,
                durationText: durText,
                durationInTrafficText: durTrafficText,
                trafficDelaySeconds: totalDelaySeconds,
                routeSummary: summary.isNotEmpty ? 'via $summary' : 'Direct Route',
                trafficStatus: trafficStatus,
                trafficColor: trafficColor,
              ),
            );
          }

          if (results.isNotEmpty) {
            return results;
          }
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error fetching real Google directions with traffic: $e');
      }
    }

    // OSRM REAL ROAD FALLBACK BEFORE OFFLINE CURVE
    final osrmFallback = await WebRoadRoutingHelper.fetchOsrmRealRoutes(
      origin: origin,
      destination: destination,
      waypoints: waypoints,
    );
    if (osrmFallback.isNotEmpty) {
      return osrmFallback;
    }

    // OFFLINE MULTI-STOP CURVED FALLBACK
    return WebRoadRoutingHelper.buildOfflineCurvedRealRoutes(
      origin: origin,
      destination: destination,
      waypoints: waypoints,
    );
  }

  /// Create Ultra-Compact Google Maps Style Callout Badge Pins for Midpoint Route Callouts
  Future<BitmapDescriptor> _buildRouteCalloutBadge({
    required String timeText,
    required String subText,
    required bool isSelected,
    required Color trafficColor,
  }) async {
    const double pixelRatio = 3.0;
    const double logicalWidth = 74;
    const double logicalHeight = 24;

    final double width = logicalWidth * pixelRatio;
    final double height = logicalHeight * pixelRatio;

    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(pictureRecorder);
    canvas.scale(pixelRatio);

    final RRect rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(1, 1, logicalWidth - 2, logicalHeight - 2),
      const Radius.circular(11),
    );

    // Soft Drop Shadow
    final Paint shadowPaint = Paint()
      ..color = Colors.black.withOpacity(isSelected ? 0.30 : 0.15)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawRRect(rect.shift(const Offset(0, 1.5)), shadowPaint);

    // Background Pill Fill
    final Paint bgPaint = Paint()
      ..color = isSelected ? const Color(0xFF0F172A) : Colors.white;
    canvas.drawRRect(rect, bgPaint);

    // Border Stroke
    final Paint borderPaint = Paint()
      ..color = isSelected ? trafficColor : const Color(0xFFCBD5E1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelected ? 1.8 : 1.0;
    canvas.drawRRect(rect, borderPaint);

    // Small Traffic Status Dot
    final Paint dotPaint = Paint()..color = trafficColor;
    canvas.drawCircle(const Offset(9, logicalHeight / 2), 2.8, dotPaint);

    // Clean Compact Time Text (e.g. "24 mins" -> "24m", "351 mins" -> "5h 51m")
    final String cleanTime = WebRoadRoutingHelper.formatCalloutTime(timeText);

    final TextPainter timePainter = TextPainter(textDirection: TextDirection.ltr);
    timePainter.text = TextSpan(
      text: cleanTime,
      style: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w900,
        color: isSelected ? Colors.white : const Color(0xFF0F172A),
        letterSpacing: 0.2,
      ),
    );
    timePainter.layout();
    timePainter.paint(
      canvas,
      Offset(15 + ((logicalWidth - 18 - timePainter.width) / 2), (logicalHeight / 2) - (timePainter.height / 2)),
    );

    final ui.Image image = await pictureRecorder.endRecording().toImage(width.toInt(), height.toInt());
    final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData != null) {
      return BitmapDescriptor.bytes(
        byteData.buffer.asUint8List(),
        imagePixelRatio: pixelRatio,
      );
    }
    return BitmapDescriptor.defaultMarker;
  }

  /// Select Alternative Route Option (Route A vs Route B)
  void selectRouteOption(int index) {
    DriverPreferencesService.instance.triggerHaptic(selection: true);
    if (realRouteResults.isEmpty) return;

    selectedRouteOption.value = index.clamp(0, realRouteResults.length - 1);
    final selectedRoute = realRouteResults[selectedRouteOption.value];

    routeDistance.value = selectedRoute.distanceText;
    routeDuration.value = selectedRoute.durationInTrafficText;
    trafficCondition.value = selectedRoute.trafficStatus;

    speakInstruction('Switched to ${selectedRoute.routeSummary}. ${selectedRoute.durationInTrafficText} in current traffic.');

    if (selectedBooking.value != null && currentPosition.value != null) {
      final booking = selectedBooking.value!;
      final driverPos = currentPosition.value!;
      final pickup = (booking.pickupLocation != null && booking.pickupLocation!.latitude != 0)
          ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
          : driverPos;
      final dropoff = (booking.dropoffLocation != null && booking.dropoffLocation!.latitude != 0)
          ? LatLng(booking.dropoffLocation!.latitude, booking.dropoffLocation!.longitude)
          : LatLng(pickup.latitude + 0.015, pickup.longitude + 0.015);

      final rPoints = selectedRoute.points;
      final LatLng snappedPickup = rPoints.isNotEmpty ? rPoints.first : pickup;
      final LatLng snappedDropoff = rPoints.isNotEmpty ? rPoints.last : dropoff;

      final driverToPickupCached = _routeCache[_getCacheKey(driverPos, snappedPickup)] ??
          _routeCache[_getCacheKey(driverPos, pickup)] ??
          (_lastApproachRoutePointsByBookingId[booking.id] ??
              (_lastApproachRoutePoints.isNotEmpty ? _lastApproachRoutePoints : [driverPos, snappedPickup]));

      _updateMultiRoutePolylinesAndInfo(
        booking: booking,
        driverPos: driverPos,
        pickup: snappedPickup,
        dropoff: snappedDropoff,
        rawPickup: pickup,
        rawDropoff: dropoff,
        driverToPickupPoints: driverToPickupCached,
        realRoutes: realRouteResults,
        updateCamera: false,
      );
    }
  }

  IconData _getManeuverIcon(String maneuver, String htmlText) {
    final m = maneuver.toLowerCase();
    final txt = htmlText.toLowerCase();

    if (m.contains('right') || txt.contains('turn right')) {
      if (m.contains('slight') || txt.contains('slight right')) {
        return Iconsax.arrow_right_3;
      }
      if (m.contains('sharp') || txt.contains('sharp right')) {
        return Iconsax.arrow_right_1;
      }
      return Iconsax.arrow_right_1;
    }
    if (m.contains('left') || txt.contains('turn left')) {
      if (m.contains('slight') || txt.contains('slight left')) {
        return Iconsax.arrow_left_2;
      }
      if (m.contains('sharp') || txt.contains('sharp left')) {
        return Iconsax.arrow_left_1;
      }
      return Iconsax.arrow_left_1;
    }
    if (m.contains('roundabout') || txt.contains('roundabout')) {
      return Iconsax.refresh;
    }
    if (m.contains('uturn') || txt.contains('u-turn')) {
      return Iconsax.rotate_left;
    }
    if (m.contains('keep-left') || txt.contains('keep left') || txt.contains('fork left')) {
      return Iconsax.arrow_left_3;
    }
    if (m.contains('keep-right') || txt.contains('keep right') || txt.contains('fork right')) {
      return Iconsax.arrow_right_3;
    }
    if (txt.contains('merge') || m.contains('merge')) {
      return Iconsax.import;
    }

    return Iconsax.arrow_up_3;
  }

  String _cleanHtmlInstruction(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Enter In-App 3D Voice Navigation Mode
  void startInAppNavigation(BookingModel booking) {
    DriverPreferencesService.instance.triggerHaptic(heavy: true);
    selectedBooking.value = booking;
    isNavigating.value = true;
    isCameraLockedToDriver.value = true;
    activeNavStepIndex.value = 0;
    _lastAnnouncedStepIndex = -1;

    final driverPos = currentPosition.value ?? const LatLng(5.6037, -0.1870);
    final pickup = (booking.pickupLocation != null && booking.pickupLocation!.latitude != 0)
        ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
        : driverPos;

    // Set 3D Navigation Cockpit Perspective Camera Angle (60 degree tilt, zoom 18.2)
    double initialBearing = currentBearing.value != 0
        ? currentBearing.value
        : Geolocator.bearingBetween(
            driverPos.latitude, driverPos.longitude, pickup.latitude, pickup.longitude);

    _safeAnimateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: driverPos,
          zoom: 18.2,
          tilt: 60.0,
          bearing: initialBearing,
        ),
      ),
    );

    if (realRouteResults.isNotEmpty && realRouteResults.first.navSteps.isNotEmpty) {
      final firstStep = realRouteResults.first.navSteps.first;
      currentInstruction.value = firstStep.instruction;
      nextManeuverIcon.value = firstStep.icon;
      nextManeuverDistance.value = 'In ${firstStep.distanceMeters} m';

      if (realRouteResults.first.navSteps.length > 1) {
        nextUpcomingInstruction.value = 'Then ${realRouteResults.first.navSteps[1].instruction}';
      }
      speakInstruction('Starting 3D navigation. In ${firstStep.distanceMeters} meters, ${firstStep.instruction}');
    } else {
      currentInstruction.value = 'Head to Pickup: ${booking.pickupAddress}';
      nextManeuverIcon.value = Iconsax.location;
      nextUpcomingInstruction.value = 'Deliver to: ${booking.dropoffAddress}';
      speakInstruction('Starting 3D navigation to pickup location. Drive safely.');
    }
  }

  /// Exit 3D Navigation Mode back to Overview Mode
  void exitInAppNavigation() {
    DriverPreferencesService.instance.triggerHaptic(selection: true);
    isNavigating.value = false;
    try {
      flutterTts.stop();
    } catch (_) {}
    if (selectedBooking.value != null) {
      reframeSelectedRoute();
    } else {
      if (currentPosition.value != null && mapController != null) {
        _safeAnimateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(target: currentPosition.value!, zoom: 14.0, tilt: 0, bearing: 0),
          ),
        );
      }
    }
  }

  /// Toggle Live Google Maps Traffic Conditions
  void toggleTraffic() {
    DriverPreferencesService.instance.triggerHaptic(selection: true);
    final nextTraffic = !isTrafficEnabled.value;
    DriverPreferencesService.instance.setTrafficOverlay(nextTraffic);
    if (nextTraffic) {
      Get.snackbar('Traffic Overlay Active', 'Live traffic congestion lines are now visible on the map.',
          snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.green, colorText: Colors.white);
    }
  }

  /// Launch External Turn-by-Turn GPS Navigation (Google Maps / Waze / In-App)
  Future<void> openExternalTurnByTurnNavigation(LatLng destination) async {
    DriverPreferencesService.instance.triggerHaptic();
    final preferred = DriverPreferencesService.instance.preferredMapNav.value;

    if (preferred == 'In-App Navigation' && selectedBooking.value != null) {
      startInAppNavigation(selectedBooking.value!);
      return;
    }

    if (preferred == 'Waze') {
      final wazeUri = Uri.parse('waze://?ll=${destination.latitude},${destination.longitude}&navigate=yes');
      final wazeWebUri = Uri.parse('https://waze.com/ul?ll=${destination.latitude},${destination.longitude}&navigate=yes');
      if (await canLaunchUrl(wazeUri)) {
        await launchUrl(wazeUri);
        return;
      } else if (await canLaunchUrl(wazeWebUri)) {
        await launchUrl(wazeWebUri, mode: LaunchMode.externalApplication);
        return;
      }
    }

    final googleMapsUrl = Uri.parse('google.navigation:q=${destination.latitude},${destination.longitude}&mode=d');
    final webUrl = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${destination.latitude},${destination.longitude}');

    if (await canLaunchUrl(googleMapsUrl)) {
      await launchUrl(googleMapsUrl);
    } else if (await canLaunchUrl(webUrl)) {
      await launchUrl(webUrl, mode: LaunchMode.externalApplication);
    } else {
      Get.snackbar('GPS Navigation', 'Unable to launch maps application.',
          snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.orange, colorText: Colors.white);
    }
  }

  /// Restore Online/Offline Status from Firestore on Fresh Launch
  Future<void> checkInitialDriverStatus() async {
    try {
      final authRepo = Get.find<AuthenticationRepository>();
      final isCompanyDriver = GetStorage().read('is_company_driver') == true;
      final driver = await authRepo.fetchDriverDetails();
      if (driver != null) {
        currentDriver.value = driver;
        currentDriver.refresh();

        if (isCompanyDriver) {
          final isDutyActive = driver.status == 'online' || driver.status == 'busy';
          isOnline.value = isDutyActive;
          if (isDutyActive) {
            startLocationUpdates();
          } else if (activeTasks.isEmpty) {
            stopLocationUpdates();
          }
          fetchActiveTasks();
          return;
        }

        if (driver.isBusiness) {
          stopLocationUpdates();
          _startFleetLiveStream(driver.id);
          await authRepo.clearBusinessOwnerOfficeTelemetry();

          if (driver.canWork) {
            // Corporate Fleet Accounts are always-on dispatch consoles (load board + live fleet map active automatically)
            isOnline.value = true;
            fetchAvailableBookings();
            fetchActiveTasks();
          } else {
            isOnline.value = false;
            if (driver.status == 'online') {
              await authRepo.updateDriverStatus('offline', isBusinessOwner: true);
            }
          }
          return;
        }

        if (driver.canWork && driver.status == 'online') {
          isOnline.value = true;
          startLocationUpdates();
          fetchAvailableBookings();
          fetchActiveTasks();
        } else if (driver.status == 'online' && !driver.canWork) {
          isOnline.value = false;
          await authRepo.updateDriverStatus('offline');
        }
      }
    } catch (_) {}
  }

  /// Create Ultra-HD, Sharp Vector Pins for Job, Pickup, Dropoff & Driver (3.0x Density)
  Future<void> loadCustomMarkerIcons() async {
    try {
      customDriverMarkerIcon = await _buildDriverLocationMarker();
    } catch (e) {
      if (kDebugMode) print('Error loading driver truck marker in driver_dashboard: $e');
    }

    try {
      customJobMarkerIcon = await _buildCustomPinMarker(
        mainColor: const Color(0xFFF5AB02),
        secondaryColor: const Color(0xFFD98E00),
        accentColor: const Color(0xFFFBBF24),
        badgeText: 'JOB',
        iconData: Iconsax.box,
      );
    } catch (_) {
      customJobMarkerIcon = BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
    }

    try {
      customPickupMarkerIcon = await buildPickupMarkerIcon();
    } catch (_) {
      customPickupMarkerIcon = BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen);
    }

    try {
      customDropoffMarkerIcon = await buildDropoffMarkerIcon();
    } catch (_) {
      customDropoffMarkerIcon = BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed);
    }

    updateMarkersWithBookings();
  }

  /// Mathematical Anchor Ratio for Pin Markers: (cx / logicalWidth, tipY / logicalHeight)
  /// logicalWidth = 54, logicalHeight = 70, tipY = 66 -> Offset(0.5, 66 / 70) = Offset(0.5, 0.943)
  static const Offset pinAnchor = Offset(0.5, 66.0 / 70.0);

  /// Advanced 3D Vector Pin Builder with Ground Halo, Top Badge, Gloss Sheen & Precision Needle Anchor
  Future<BitmapDescriptor> _buildCustomPinMarker({
    required Color mainColor,
    required Color secondaryColor,
    required Color accentColor,
    required String badgeText,
    String? letter,
    IconData? iconData,
  }) async {
    const double pixelRatio = 3.0;
    const double logicalWidth = 54;
    const double logicalHeight = 70;

    final double width = logicalWidth * pixelRatio;
    final double height = logicalHeight * pixelRatio;

    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(pictureRecorder);
    canvas.scale(pixelRatio);

    const double cx = logicalWidth / 2;
    const double cy = 27;
    const double radius = 17;
    const double tipY = 66.0;

    // 1. Ground Contact Shadow & Radar Target Pulse Rings
    final Paint shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.28)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(cx, tipY + 1.0), width: 16, height: 5),
      shadowPaint,
    );

    // Subtle Ground Target Ring centered at exact needle tip contact point
    final Paint pulseRingPaint = Paint()
      ..color = mainColor.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(cx, tipY + 1.0), width: 12, height: 4),
      pulseRingPaint,
    );

    // 2. High-Precision Teardrop Pin Path with Smooth Bezier Shoulders
    final Path pinPath = Path();
    pinPath.moveTo(cx, tipY);
    pinPath.cubicTo(cx - 3, tipY - 8, cx - radius, cy + 12, cx - radius, cy);
    pinPath.arcToPoint(
      const Offset(cx + radius, cy),
      radius: const Radius.circular(radius),
      clockwise: true,
    );
    pinPath.cubicTo(cx + radius, cy + 12, cx + 3, tipY - 8, cx, tipY);
    pinPath.close();

    // 3. Rich Gradient Pin Fill
    final Paint pinPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(cx, cy - radius),
        const Offset(cx, tipY),
        [mainColor, secondaryColor],
      );
    canvas.drawPath(pinPath, pinPaint);

    // 4. Dark Outer Contrast Casing Outline
    final Paint borderPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawPath(pinPath, borderPaint);

    // 5. Specular 3D Gloss Highlight on Top Rim
    final Path glossPath = Path();
    glossPath.addArc(
      Rect.fromCircle(center: const Offset(cx, cy), radius: radius - 1.5),
      3.14 * 1.15,
      3.14 * 0.70,
    );
    final Paint glossPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.40)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(glossPath, glossPaint);

    // 6. Inner Core Circular Base
    final Paint coreShadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.20)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
    canvas.drawCircle(const Offset(cx, cy + 1), 10.5, coreShadow);

    final Paint whiteCorePaint = Paint()..color = Colors.white;
    canvas.drawCircle(const Offset(cx, cy), 10.5, whiteCorePaint);

    final Paint innerRingPaint = Paint()
      ..color = accentColor.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(const Offset(cx, cy), 9.0, innerRingPaint);

    // 7. Center Emblem (Bold Letter A / B or Icon)
    if (letter != null && letter.isNotEmpty) {
      final TextPainter letterPainter = TextPainter(textDirection: ui.TextDirection.ltr);
      letterPainter.text = TextSpan(
        text: letter,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w900,
          color: secondaryColor,
          letterSpacing: -0.5,
        ),
      );
      letterPainter.layout();
      letterPainter.paint(
        canvas,
        Offset(cx - (letterPainter.width / 2), cy - (letterPainter.height / 2)),
      );
    } else if (iconData != null) {
      final TextPainter iconPainter = TextPainter(textDirection: ui.TextDirection.ltr);
      iconPainter.text = TextSpan(
        text: String.fromCharCode(iconData.codePoint),
        style: TextStyle(
          fontSize: 12,
          fontFamily: iconData.fontFamily,
          package: iconData.fontPackage,
          color: secondaryColor,
        ),
      );
      iconPainter.layout();
      iconPainter.paint(
        canvas,
        Offset(cx - (iconPainter.width / 2), cy - (iconPainter.height / 2)),
      );
    }

    // 8. Floating Top Micro-Pill Tag ("PICKUP" / "DROPOFF" / "STOP" / "JOB")
    if (badgeText.isNotEmpty) {
      const double pillWidth = 42;
      const double pillHeight = 13;
      final RRect pillRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: const Offset(cx, 8), width: pillWidth, height: pillHeight),
        const Radius.circular(6.5),
      );

      final Paint pillShadow = Paint()
        ..color = Colors.black.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
      canvas.drawRRect(pillRect.shift(const Offset(0, 1)), pillShadow);

      final Paint pillBg = Paint()..color = const Color(0xFF0F172A);
      canvas.drawRRect(pillRect, pillBg);

      final Paint pillBorder = Paint()
        ..color = mainColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawRRect(pillRect, pillBorder);

      final TextPainter pillTextPainter = TextPainter(textDirection: ui.TextDirection.ltr);
      pillTextPainter.text = TextSpan(
        text: badgeText,
        style: const TextStyle(
          fontSize: 7.0,
          fontWeight: FontWeight.w900,
          color: Colors.white,
          letterSpacing: 0.6,
        ),
      );
      pillTextPainter.layout();
      pillTextPainter.paint(
        canvas,
        Offset(cx - (pillTextPainter.width / 2), 8 - (pillTextPainter.height / 2)),
      );
    }

    final ui.Image image = await pictureRecorder.endRecording().toImage(width.toInt(), height.toInt());
    final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData != null) {
      return BitmapDescriptor.bytes(
        byteData.buffer.asUint8List(),
        imagePixelRatio: pixelRatio,
      );
    }
    return BitmapDescriptor.defaultMarker;
  }

  /// Builds high-definition custom Emerald Green Pickup Point pin (Origin 'A')
  Future<BitmapDescriptor> buildPickupMarkerIcon() async {
    return _buildCustomPinMarker(
      mainColor: const Color(0xFF10B981),      // Vivid Emerald
      secondaryColor: const Color(0xFF047857),  // Deep Forest Green
      accentColor: const Color(0xFF34D399),     // Mint highlight
      badgeText: 'PICKUP',
      letter: 'A',
    );
  }

  /// Builds high-definition custom Crimson Red Dropoff Point pin (Destination 'B')
  Future<BitmapDescriptor> buildDropoffMarkerIcon() async {
    return _buildCustomPinMarker(
      mainColor: const Color(0xFFEF4444),      // Crimson Red
      secondaryColor: const Color(0xFFB91C1C),  // Deep Ruby Red
      accentColor: const Color(0xFFF87171),     // Coral highlight
      badgeText: 'DROPOFF',
      letter: 'B',
    );
  }

  /// Builds numbered Amber Gold Intermediate Stop pin (Stop '1', '2', etc.)
  Future<BitmapDescriptor> buildStopMarkerIcon(int index) async {
    return _buildCustomPinMarker(
      mainColor: const Color(0xFFF59E0B),      // Amber Gold
      secondaryColor: const Color(0xFFB45309),  // Deep Amber Bronze
      accentColor: const Color(0xFFFBBF24),     // Golden highlight
      badgeText: 'STOP $index',
      letter: '$index',
    );
  }

  final Map<String, BitmapDescriptor> _topDownTruckCache = {};

  Future<BitmapDescriptor> getCachedTopDownTruckMarker({
    Color containerColor = const Color(0xFF0F172A),
    Color cabColor = const Color(0xFF0088FF),
    Color roofAccentColor = Colors.white,
    String label = 'DRIVER',
    double scale = 0.50,
  }) async {
    final String key = '${containerColor.value}_${cabColor.value}_${roofAccentColor.value}_${label}_$scale';
    if (_topDownTruckCache.containsKey(key)) {
      return _topDownTruckCache[key]!;
    }
    final icon = await buildTopDownTruckMarker(
      containerColor: containerColor,
      cabColor: cabColor,
      roofAccentColor: roofAccentColor,
      label: label,
      scale: scale,
    );
    _topDownTruckCache[key] = icon;
    return icon;
  }

  Future<BitmapDescriptor> _buildDriverLocationMarker({String label = 'DRIVER'}) async {
    return getCachedTopDownTruckMarker(
      containerColor: const Color(0xFF0F172A),
      cabColor: const Color(0xFF0088FF),
      label: label,
    );
  }

  Future<BitmapDescriptor> buildTopDownTruckMarker({
    Color containerColor = const Color(0xFF0F172A),
    Color cabColor = const Color(0xFF0088FF),
    Color roofAccentColor = Colors.white,
    String label = 'DRIVER',
    double scale = 0.50,
  }) async {
    const double pixelRatio = 3.0;
    const double logicalWidth = 56;
    const double logicalHeight = 112;

    final double width = (logicalWidth * scale) * pixelRatio;
    final double height = (logicalHeight * scale) * pixelRatio;

    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(pictureRecorder);
    canvas.scale(pixelRatio * scale);

    const double cx = logicalWidth / 2;
    const double cy = logicalHeight / 2;

    // 1. Headlight Night/Day Beam Cone Glow (Projected onto Road Ahead)
    final Path headlightBeamPath = Path();
    headlightBeamPath.moveTo(cx - 12, cy - 48);
    headlightBeamPath.lineTo(cx - 24, cy - 72);
    headlightBeamPath.lineTo(cx + 24, cy - 72);
    headlightBeamPath.lineTo(cx + 12, cy - 48);
    headlightBeamPath.close();

    final Paint beamPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(cx, cy - 48),
        const Offset(cx, cy - 72),
        [const Color(0xFFFEF08A).withOpacity(0.45), const Color(0xFFFEF08A).withOpacity(0.0)],
      );
    canvas.drawPath(headlightBeamPath, beamPaint);

    // 2. Realistic Multi-Layered Drop Shadow
    final Paint shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.38)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: const Offset(cx + 2.5, cy + 3.5), width: 38, height: 96),
        const Radius.circular(10),
      ),
      shadowPaint,
    );

    // 3. Heavy Triple Axle Wheels / Tires with Alloy Rims
    final Paint tirePaint = Paint()..color = const Color(0xFF111827);
    final Paint rimPaint = Paint()..color = const Color(0xFF64748B);

    // Front Steering Axle
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(cx - 22, cy - 35, 6, 14), const Radius.circular(2.5)), tirePaint);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(cx + 16, cy - 35, 6, 14), const Radius.circular(2.5)), tirePaint);
    canvas.drawRect(const Rect.fromLTWH(cx - 21, cy - 30, 4, 4), rimPaint);
    canvas.drawRect(const Rect.fromLTWH(cx + 17, cy - 30, 4, 4), rimPaint);

    // Rear Dual Axle Drive 1
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(cx - 22, cy + 14, 6, 16), const Radius.circular(2.5)), tirePaint);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(cx + 16, cy + 14, 6, 16), const Radius.circular(2.5)), tirePaint);
    canvas.drawRect(const Rect.fromLTWH(cx - 21, cy + 20, 4, 4), rimPaint);
    canvas.drawRect(const Rect.fromLTWH(cx + 17, cy + 20, 4, 4), rimPaint);

    // Rear Dual Axle Drive 2
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(cx - 22, cy + 34, 6, 15), const Radius.circular(2.5)), tirePaint);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(cx + 16, cy + 34, 6, 15), const Radius.circular(2.5)), tirePaint);
    canvas.drawRect(const Rect.fromLTWH(cx - 21, cy + 39, 4, 4), rimPaint);
    canvas.drawRect(const Rect.fromLTWH(cx + 17, cy + 39, 4, 4), rimPaint);

    // 4. Side View Mirrors & Antenna Guards
    final Paint mirrorPaint = Paint()..color = const Color(0xFF1E293B);
    final Paint mirrorGlassPaint = Paint()..color = const Color(0xFF94A3B8);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(cx - 24, cy - 43, 5, 9), const Radius.circular(1.5)), mirrorPaint);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(cx + 19, cy - 43, 5, 9), const Radius.circular(1.5)), mirrorPaint);
    canvas.drawRect(const Rect.fromLTWH(cx - 23, cy - 42, 2, 7), mirrorGlassPaint);
    canvas.drawRect(const Rect.fromLTWH(cx + 21, cy - 42, 2, 7), mirrorGlassPaint);

    // 5. Rear Freight Container Body (Corrugated Steel)
    final RRect containerRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(cx - 17, cy - 14, 34, 66),
      const Radius.circular(6),
    );

    final Paint containerShaderPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(cx - 17, cy),
        const Offset(cx + 17, cy),
        [
          containerColor,
          Color.lerp(containerColor, Colors.white, 0.18)!,
          containerColor,
        ],
        [0.0, 0.5, 1.0],
      );
    canvas.drawRRect(containerRect, containerShaderPaint);

    // Container Roof Rib Lines
    final Paint ribPaint = Paint()
      ..color = Colors.white.withOpacity(0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    for (double y = cy - 8; y <= cy + 46; y += 8) {
      canvas.drawLine(Offset(cx - 14, y), Offset(cx + 14, y), ribPaint);
    }

    // Metallic Center Top Rib Highlight
    final Paint roofHighlightPaint = Paint()..color = Colors.white.withOpacity(0.22);
    canvas.drawRect(const Rect.fromLTWH(cx - 3, cy - 12, 6, 62), roofHighlightPaint);

    // Rear Container Door Lock Bars
    final Paint doorBarPaint = Paint()..color = const Color(0xFF94A3B8);
    canvas.drawRect(const Rect.fromLTWH(cx - 8, cy + 50, 2, 3), doorBarPaint);
    canvas.drawRect(const Rect.fromLTWH(cx + 6, cy + 50, 2, 3), doorBarPaint);

    // 6. Aerodynamic Front Cabin / Engine Hood
    final Path cabPath = Path();
    cabPath.moveTo(cx - 17, cy - 14);
    cabPath.lineTo(cx - 17, cy - 38);
    cabPath.quadraticBezierTo(cx - 17, cy - 48, cx - 8, cy - 49);
    cabPath.lineTo(cx + 8, cy - 49);
    cabPath.quadraticBezierTo(cx + 17, cy - 48, cx + 17, cy - 38);
    cabPath.lineTo(cx + 17, cy - 14);
    cabPath.close();

    final Paint cabShaderPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(cx, cy - 49),
        const Offset(cx, cy - 14),
        [
          Color.lerp(cabColor, Colors.white, 0.28)!,
          cabColor,
          Color.lerp(cabColor, Colors.black, 0.25)!,
        ],
        [0.0, 0.5, 1.0],
      );
    canvas.drawPath(cabPath, cabShaderPaint);

    // Cabin Border Casing
    final Paint cabBorderPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawPath(cabPath, cabBorderPaint);

    // Curved Tinted Windshield Glass
    final Path windshieldPath = Path();
    windshieldPath.moveTo(cx - 13, cy - 31);
    windshieldPath.lineTo(cx + 13, cy - 31);
    windshieldPath.quadraticBezierTo(cx + 12, cy - 41, cx + 5, cy - 42);
    windshieldPath.lineTo(cx - 5, cy - 42);
    windshieldPath.quadraticBezierTo(cx - 12, cy - 41, cx - 13, cy - 31);
    windshieldPath.close();

    final Paint glassPaint = Paint()..color = const Color(0xFF0F172A);
    canvas.drawPath(windshieldPath, glassPaint);

    final Paint glassGlarePaint = Paint()
      ..color = const Color(0xFF38BDF8).withOpacity(0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawLine(const Offset(cx - 9, cy - 34), const Offset(cx - 3, cy - 40), glassGlarePaint);

    // Xenon Headlights
    final Paint headlightPaint = Paint()..color = const Color(0xFFFEF08A);
    final Paint headlightGlowPaint = Paint()..color = Colors.white;
    canvas.drawCircle(const Offset(cx - 12, cy - 49), 2.8, headlightPaint);
    canvas.drawCircle(const Offset(cx + 12, cy - 49), 2.8, headlightPaint);
    canvas.drawCircle(const Offset(cx - 12, cy - 49), 1.2, headlightGlowPaint);
    canvas.drawCircle(const Offset(cx + 12, cy - 49), 1.2, headlightGlowPaint);

    // 7. Floating HD Label Pill Tag
    if (label.isNotEmpty) {
      final String tagText = label.length > 8 ? label.substring(0, 8).toUpperCase() : label.toUpperCase();
      final RRect tagRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy + 12), width: 38, height: 14),
        const Radius.circular(5),
      );
      final Paint tagBgPaint = Paint()..color = const Color(0xFF0F172A).withOpacity(0.92);
      final Paint tagBorderPaint = Paint()
        ..color = Colors.white.withOpacity(0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;

      canvas.drawRRect(tagRect, tagBgPaint);
      canvas.drawRRect(tagRect, tagBorderPaint);

      final TextPainter tagPainter = TextPainter(textDirection: ui.TextDirection.ltr);
      tagPainter.text = TextSpan(
        text: tagText,
        style: TextStyle(
          fontSize: 7.5,
          fontWeight: FontWeight.w900,
          color: roofAccentColor,
          letterSpacing: 0.5,
        ),
      );
      tagPainter.layout();
      tagPainter.paint(canvas, Offset(cx - (tagPainter.width / 2), (cy + 12) - (tagPainter.height / 2)));
    }

    final ui.Image image = await pictureRecorder.endRecording().toImage(width.toInt(), height.toInt());
    final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData != null) {
      return BitmapDescriptor.bytes(
        byteData.buffer.asUint8List(),
        imagePixelRatio: pixelRatio,
      );
    }
    return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);
  }

  /// Reusable Prominent Location Access Disclosure (Google Play Location Policy compliant)
  static Future<bool> showLocationAccessDisclosure() async {
    final bool? acceptedDisclosure = await Get.dialog<bool>(
      AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.location_on_rounded, color: Color(0xFFFF6200), size: 26),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Location Access Disclosure',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5),
              ),
            ),
          ],
        ),
        content: const Text(
          'Haujzo Pro collects your precise GPS location while you use the app to match you with nearby freight jobs, provide turn-by-turn route navigation, verify arrival within pickup and drop-off terminal geofences, and share live delivery progress with shippers during active trips.\n\n'
          'Location sharing stops once you go offline with no active trips.',
          style: TextStyle(fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: const Text('Not Now', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Get.back(result: true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF6200),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text(
              'Continue',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      barrierDismissible: false,
    );
    return acceptedDisclosure == true;
  }

  /// Check and Request Location Permission
  Future<void> checkLocationPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      Get.snackbar('Location Disabled', 'Please enable location services.',
          snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.orange, colorText: Colors.white);
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      final bool acceptedDisclosure = await showLocationAccessDisclosure();
      if (!acceptedDisclosure) {
        return;
      }

      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        Get.snackbar('Permission Denied', 'Location permission is required for the driver app.',
            snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.red, colorText: Colors.white);
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      Get.snackbar('Permission Denied', 'Location permissions are permanently denied. Please enable them in settings.',
          snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.red, colorText: Colors.white);
      return;
    }

    // On Android 12+, notify driver non-blockingly if only Approximate location was granted
    if (!kIsWeb) {
      try {
        final accuracyStatus = await Geolocator.getLocationAccuracy();
        if (accuracyStatus == LocationAccuracyStatus.reduced) {
          Get.snackbar(
            'Precise Location Recommended',
            'Approximate location is active. Enable "Use precise location" in app settings for accurate turn-by-turn navigation and pickup/drop-off geofence checks.',
            snackPosition: SnackPosition.BOTTOM,
            backgroundColor: Colors.orange.shade800,
            colorText: Colors.white,
            duration: const Duration(seconds: 5),
          );
        }
      } catch (_) {}
    }

    try {
      final position = await Geolocator.getCurrentPosition();
      currentPosition.value = LatLng(position.latitude, position.longitude);
      updateDriverMarker(position);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[LOCATION] getCurrentPosition skipped: $e');
      }
    }
  }

  /// Toggle Online / Offline Status Reactively
  Future<void> toggleOnlineStatus() async {
    DriverPreferencesService.instance.triggerHaptic();
    final isCompanyDriver = GetStorage().read('is_company_driver') == true;

    // 1. Company Driver On-Duty / Off-Duty Toggle
    if (isCompanyDriver) {
      if (isOnline.value && activeTasks.isNotEmpty) {
        Get.snackbar(
          'Active Trip In Progress',
          'You cannot go Off Duty while assigned to an active cargo delivery. Complete the delivery first.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.orange.shade800,
          colorText: Colors.white,
          duration: const Duration(seconds: 4),
        );
        return;
      }

      final nextOnline = !isOnline.value;
      isOnline.value = nextOnline;

      if (nextOnline) {
        await checkLocationPermission();
        startLocationUpdates();
        availableBookings.clear();
        fetchActiveTasks();
        Get.snackbar(
          'On Duty',
          'You are now live on your company fleet map and ready for dispatched trips.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: const Color(0xFF10B981),
          colorText: Colors.white,
        );
      } else {
        stopLocationUpdates();
        availableBookings.clear();
        Get.snackbar(
          'Off Duty',
          'GPS sharing paused. Your fleet manager sees you as Off Duty.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.blueGrey.shade700,
          colorText: Colors.white,
        );
      }

      try {
        final authRepo = Get.find<AuthenticationRepository>();
        await authRepo.updateDriverStatus(nextOnline ? 'online' : 'offline');
      } catch (_) {}
      return;
    }

    // 2. Business Fleet Accounts are always-on dispatch consoles (no Online/Offline toggle)
    if (isBusinessAccount) {
      final driver = currentDriver.value;
      if (driver != null && driver.canWork) {
        isOnline.value = true;
        if (bookingsSubscription == null) fetchAvailableBookings();
        _startFleetLiveStream(driver.id);
      }
      return;
    }

    // 3. Solo Driver: Verify Didit & Admin approval before going ONLINE
    if (!isOnline.value) {
      try {
        final authRepo = Get.find<AuthenticationRepository>();
        final driver = await authRepo.fetchDriverDetails();

        if (driver == null) {
          Get.snackbar('Account Error', 'Unable to retrieve driver profile. Please sign in again.',
              snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.red, colorText: Colors.white);
          return;
        }

        if (!driver.isVerified) {
          Get.defaultDialog(
            title: 'Identity Verification Required',
            middleText: 'Please complete your Didit verification before going online to receive jobs.',
            textConfirm: 'Start Verification',
            textCancel: 'Cancel',
            confirmTextColor: Colors.white,
            buttonColor: AvailColors.primary,
            onConfirm: () {
              Get.back();
              Get.to(() => const DiditVerificationScreen());
            },
          );
          return;
        }

        if (!driver.isApprovedByAdmin) {
          final isRejected = driver.adminApprovalStatus.toLowerCase() == 'rejected';
          Get.defaultDialog(
            title: isRejected ? 'Application Declined' : 'Pending Admin Approval',
            middleText: isRejected
                ? 'Your driver application was declined by the administrator.\nReason: ${driver.adminRejectionReason.isNotEmpty ? driver.adminRejectionReason : "Credentials require review."}'
                : 'Your Didit verification is complete! However, your account is awaiting final approval from the admin before you can go online and accept delivery jobs.',
            textConfirm: 'View Status',
            textCancel: 'Close',
            confirmTextColor: Colors.white,
            buttonColor: isRejected ? Colors.red : Colors.orange,
            onConfirm: () {
              Get.back();
              Get.to(() => const DiditVerificationScreen());
            },
          );
          return;
        }
      } catch (e) {
        debugPrint('[ONLINE STATUS ERROR] $e');
      }
    }

    final isBiz = currentDriver.value?.isBusiness ?? false;
    isOnline.value = !isOnline.value;

    if (isOnline.value) {
      if (isBiz) {
        // Business Dispatch Desk: receive marketplace job requests & watch live fleet trucks (no office GPS broadcast)
        stopLocationUpdates();
        final bizId = currentDriver.value?.id ?? FirebaseAuth.instance.currentUser?.uid ?? '';
        if (bizId.isNotEmpty) _startFleetLiveStream(bizId);
      } else {
        startLocationUpdates();
      }
      fetchAvailableBookings();
      fetchActiveTasks();
      Get.snackbar(
        'Online',
        isBiz ? 'Dispatch desk online: Receiving freight offers for your fleet.' : 'Ready to receive freight jobs nearby.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.green,
        colorText: Colors.white,
      );
    } else {
      if (isBiz) {
        stopLocationUpdates();
        stopFetchingBookings();
      } else if (activeTasks.isEmpty) {
        stopLocationUpdates();
        stopFetchingBookings();
      } else {
        bookingsSubscription?.cancel();
        availableBookings.clear();
        updateMarkersWithBookings();
      }
      Get.snackbar(
        'Offline',
        isBiz
            ? 'Dispatch desk paused for new offers. Live fleet truck tracking remains active.'
            : 'Going offline for new offers. Active task navigation remains active.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.grey,
        colorText: Colors.white,
      );
    }

    try {
      final authRepo = Get.find<AuthenticationRepository>();
      await authRepo.updateDriverStatus(isOnline.value ? 'online' : 'offline', isBusinessOwner: isBiz);
    } catch (_) {}
  }

  final RxBool isRefreshing = false.obs;

  Future<void> makePhoneCall(String phoneNumber) async {
    if (phoneNumber.isEmpty) {
      Get.snackbar('Contact', 'No phone number available for this contact.',
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    final Uri url = Uri.parse('tel:$phoneNumber');
    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url);
      } else {
        Get.snackbar('Error', 'Could not launch phone dialer for $phoneNumber.',
            snackPosition: SnackPosition.BOTTOM);
      }
    } catch (e) {
      Get.snackbar('Error', 'Error launching dialer: $e', snackPosition: SnackPosition.BOTTOM);
    }
  }

  String _normalizeTaskStatus(String rawStatus) {
    final clean = rawStatus.toLowerCase().trim().replaceAll(RegExp(r'[^a-z]'), '');
    if (clean.contains('deliver') || clean.contains('complete') || clean.contains('done') || clean.contains('finish')) {
      return 'delivered';
    }
    if (clean.contains('transit') || clean.contains('picked') || clean.contains('loaded') || clean.contains('started')) {
      return 'in_transit';
    }
    if (clean.contains('arrived') || clean.contains('loading') || clean.contains('atpickup')) {
      return 'arrived_pickup';
    }
    return 'en_route_pickup';
  }

  String getNormalizedTaskStatus(BookingModel booking) {
    return _normalizeTaskStatus(booking.status);
  }

  bool isWithinPickupProximity(BookingModel booking) {
    final driverPos = currentPosition.value;
    if (driverPos == null) return false;

    final pickup = booking.pickupLocation;
    if (pickup == null || (pickup.latitude == 0 && pickup.longitude == 0)) {
      return false;
    }
    final dist = Geolocator.distanceBetween(
      driverPos.latitude, driverPos.longitude,
      pickup.latitude, pickup.longitude,
    );
    return dist <= GeofenceConfigService.instance.pickupRadiusMeters.value;
  }

  bool isWithinDropoffProximity(BookingModel booking) {
    final driverPos = currentPosition.value;
    if (driverPos == null) return false;

    final dropoff = booking.dropoffLocation;
    if (dropoff == null || (dropoff.latitude == 0 && dropoff.longitude == 0)) {
      return false;
    }
    final dist = Geolocator.distanceBetween(
      driverPos.latitude, driverPos.longitude,
      dropoff.latitude, dropoff.longitude,
    );
    return dist <= GeofenceConfigService.instance.dropoffRadiusMeters.value;
  }

  void showProximityWarning(BookingModel booking) {
    DriverPreferencesService.instance.triggerHaptic(vibrate: true);
    final geofenceCfg = GeofenceConfigService.instance;
    final driverPos = currentPosition.value;
    final norm = _normalizeTaskStatus(booking.status);

    if (norm == 'en_route_pickup' || norm == 'arrived_pickup') {
      final limitLabel = geofenceCfg.formatRadiusLabel(geofenceCfg.pickupRadiusMeters.value);
      double distKm = 0;
      if (driverPos != null && booking.pickupLocation != null) {
        distKm = Geolocator.distanceBetween(
          driverPos.latitude, driverPos.longitude,
          booking.pickupLocation!.latitude, booking.pickupLocation!.longitude,
        ) / 1000;
      }
      Get.snackbar(
        'Proximity Guard',
        driverPos == null
            ? 'GPS location services are disabled or missing. Turn ON location to proceed.'
            : 'Too far from pickup (${distKm.toStringAsFixed(1)} km away). You must be within $limitLabel to mark arrival.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.orange.shade900,
        colorText: Colors.white,
      );
    } else if (norm == 'in_transit') {
      final limitLabel = geofenceCfg.formatRadiusLabel(geofenceCfg.dropoffRadiusMeters.value);
      double distKm = 0;
      if (driverPos != null && booking.dropoffLocation != null) {
        distKm = Geolocator.distanceBetween(
          driverPos.latitude, driverPos.longitude,
          booking.dropoffLocation!.latitude, booking.dropoffLocation!.longitude,
        ) / 1000;
      }
      Get.snackbar(
        'Proximity Guard',
        driverPos == null
            ? 'GPS location services are disabled or missing. Turn ON location to proceed.'
            : 'Too far from destination (${distKm.toStringAsFixed(1)} km away). You must be within $limitLabel to complete delivery.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.orange.shade900,
        colorText: Colors.white,
      );
    }
  }

  Future<void> advanceActiveTaskStatus(BookingModel booking) async {
    DriverPreferencesService.instance.triggerHaptic(heavy: true);
    final geofenceCfg = GeofenceConfigService.instance;
    final maxPickupMeters = geofenceCfg.pickupRadiusMeters.value;
    final maxDropoffMeters = geofenceCfg.dropoffRadiusMeters.value;

    // 1. Check Location Services (GPS) Enabled
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      Get.snackbar(
        'Location Required',
        'GPS Location Services are turned OFF on your device. Please turn ON location services in settings.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade800,
        colorText: Colors.white,
        duration: const Duration(seconds: 4),
      );
      return;
    }

    // 2. Fetch fresh high-accuracy GPS position with anti-spoofing check
    Position? freshPosition;
    bool isMockLocationDetected = false;
    try {
      freshPosition = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 4),
      );
      if (!kIsWeb && freshPosition.isMocked) {
        isMockLocationDetected = true;
        freshPosition = null;
      } else {
        currentPosition.value = LatLng(freshPosition.latitude, freshPosition.longitude);
      }
    } catch (_) {
      try {
        freshPosition = await Geolocator.getLastKnownPosition();
        if (freshPosition != null) {
          if (!kIsWeb && freshPosition.isMocked) {
            isMockLocationDetected = true;
            freshPosition = null;
          } else {
            currentPosition.value = LatLng(freshPosition.latitude, freshPosition.longitude);
          }
        }
      } catch (_) {}
    }

    if (isMockLocationDetected) {
      Get.snackbar(
        'Mock Location Detected',
        'Fake GPS or mock location apps are not permitted. Please disable mock locations in your device settings to verify arrival.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade900,
        colorText: Colors.white,
        duration: const Duration(seconds: 5),
      );
      return;
    }

    if (freshPosition == null) {
      Get.snackbar(
        'GPS Signal Missing',
        'Unable to verify your GPS location. Please ensure location services and permissions are enabled.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade800,
        colorText: Colors.white,
      );
      return;
    }

    final driverLatLng = LatLng(freshPosition.latitude, freshPosition.longitude);
    final normStatus = _normalizeTaskStatus(booking.status);

    // 3. Proximity Verification against Pickup (for Arrived at Pickup & Cargo Loading)
    if (normStatus == 'en_route_pickup' || normStatus == 'arrived_pickup') {
      final pickup = booking.pickupLocation;
      if (pickup == null || (pickup.latitude == 0 && pickup.longitude == 0)) {
        Get.snackbar(
          'Location Coordinates Missing',
          'Unable to verify pickup location coordinates for this task.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.orange.shade900,
          colorText: Colors.white,
        );
        return;
      }

      final distMeters = Geolocator.distanceBetween(
        driverLatLng.latitude, driverLatLng.longitude,
        pickup.latitude, pickup.longitude,
      );

      if (distMeters > maxPickupMeters) {
        final distKm = (distMeters / 1000).toStringAsFixed(1);
        final limitLabel = geofenceCfg.formatRadiusLabel(maxPickupMeters);
        Get.snackbar(
          'Outside Pickup Range ($limitLabel)',
          'You are currently $distKm km away. You must be within $limitLabel of the pickup point to proceed.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.orange.shade900,
          colorText: Colors.white,
          duration: const Duration(seconds: 4),
        );
        return;
      }
    }

    // 4. Proximity Verification against Dropoff (for Complete Delivery)
    if (normStatus == 'in_transit') {
      final dropoff = booking.dropoffLocation;
      if (dropoff == null || (dropoff.latitude == 0 && dropoff.longitude == 0)) {
        Get.snackbar(
          'Location Coordinates Missing',
          'Unable to verify destination location coordinates for this task.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.orange.shade900,
          colorText: Colors.white,
        );
        return;
      }

      final distMeters = Geolocator.distanceBetween(
        driverLatLng.latitude, driverLatLng.longitude,
        dropoff.latitude, dropoff.longitude,
      );

      if (distMeters > maxDropoffMeters) {
        final distKm = (distMeters / 1000).toStringAsFixed(1);
        final limitLabel = geofenceCfg.formatRadiusLabel(maxDropoffMeters);
        Get.snackbar(
          'Outside Dropoff Range ($limitLabel)',
          'You are currently $distKm km away. You must be within $limitLabel of the destination to complete delivery.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.orange.shade900,
          colorText: Colors.white,
          duration: const Duration(seconds: 4),
        );
        return;
      }
    }

    // 5. Compute Next Status
    String nextStatus = 'arrived_pickup';
    String msg = 'Arrived at Pickup Location';
    String voiceMsg = 'Arrived at pickup location. Please verify cargo and start delivery.';

    if (normStatus == 'arrived_pickup') {
      nextStatus = 'in_transit';
      msg = 'Trip In Transit to Destination';
      voiceMsg = 'Starting delivery trip to destination.';
    } else if (normStatus == 'in_transit') {
      nextStatus = 'delivered';
      msg = 'Delivery Completed!';
      voiceMsg = 'Trip completed successfully. Great job!';
    }

    // Immediate optimistic removal so dashboard never displays stale "Arrived at Pickup"
    if (nextStatus == 'delivered') {
      booking.status = 'delivered';
      activeTasks.removeWhere((b) => b.id == booking.id || b.bookingId == booking.bookingId);
      activeTasks.refresh();
      selectedBooking.value = null;
      polylines.clear();
      isNavigating.value = false;

      // Sync with ActiveJobsController
      if (Get.isRegistered<ActiveJobsController>()) {
        final ajController = Get.find<ActiveJobsController>();
        ajController.activeBookings.removeWhere((b) => b.id == booking.id || b.bookingId == booking.bookingId);
        ajController.completedBookings.removeWhere((b) => b.id == booking.id || b.bookingId == booking.bookingId);
        ajController.completedBookings.insert(0, booking);
        ajController.activeBookings.refresh();
        ajController.completedBookings.refresh();
      }
    }

    // 6. Update Status (Tolerates Low Network / Offline Mode)
    try {
      Get.dialog(
        const Center(child: CircularProgressIndicator()),
        barrierDismissible: false,
      );

      final bookingRepo = Get.find<BookingRepository>();
      final authUid = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid ?? '';
      final storage = GetStorage();
      final isCompanyDriver = storage.read('is_company_driver') == true;
      final storedCompanyId = (storage.read('company_id') ?? '').toString().trim();
      final bookingCompanyId = (booking.companyId ?? '').trim();
      final effectiveDriverId = isCompanyDriver
          ? (bookingCompanyId.isNotEmpty
              ? bookingCompanyId
              : (storedCompanyId.isNotEmpty ? storedCompanyId : authUid))
          : authUid;
      final freshGeo = GeoPoint(driverLatLng.latitude, driverLatLng.longitude);

      if (nextStatus == 'delivered') {
        await bookingRepo
            .completeTripAndCalculateCommission(booking, effectiveDriverId, driverLocation: freshGeo)
            .timeout(const Duration(seconds: 15));
        if (!isCompanyDriver && Get.isRegistered<DriverEarningsController>()) {
          Get.find<DriverEarningsController>().fetchEarningsData();
        }
      } else {
        await bookingRepo
            .updateBookingStatus(booking.id, nextStatus, driverLocation: freshGeo)
            .timeout(const Duration(seconds: 10));
      }

      if (Get.isDialogOpen == true) Get.back();

      Get.snackbar('Status Updated', msg,
          snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.green, colorText: Colors.white);
    } catch (_) {
      if (Get.isDialogOpen == true) Get.back();

      Get.snackbar(
        'Offline Status Updated',
        '$msg (Saved offline - Will sync when network reconnects)',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.teal.shade700,
        colorText: Colors.white,
        duration: const Duration(seconds: 3),
      );
    }

    speakInstruction(voiceMsg);

    if (nextStatus == 'delivered') {
      fetchActiveTasks();
    } else {
      booking.status = nextStatus;
      selectedBooking.value = booking;
      _drawActiveTaskRouteOnMap(booking);
    }
  }

  /// Manual Refresh / Sync Jobs & Active Tasks
  Future<void> refreshJobsAndTasks() async {
    DriverPreferencesService.instance.triggerHaptic();
    isRefreshing.value = true;
    try {
      await checkLocationPermission();
      final isCompanyDriver = GetStorage().read('is_company_driver') == true;
      if (!isCompanyDriver) {
        fetchAvailableBookings();
      } else {
        bookingsSubscription?.cancel();
        bookingsSubscription = null;
        availableBookings.clear();
      }
      fetchActiveTasks();
      updateMarkersWithBookings();

      Get.snackbar(
        'Refreshed',
        isCompanyDriver ? 'Updated assigned company trips.' : 'Updated available freight jobs and active tasks.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.green,
        colorText: Colors.white,
        duration: const Duration(seconds: 2),
      );
    } catch (e) {
      Get.snackbar('Refresh Error', e.toString(), snackPosition: SnackPosition.BOTTOM);
    } finally {
      await Future.delayed(const Duration(milliseconds: 600));
      isRefreshing.value = false;
    }
  }

  /// Fetch Bookings that are unassigned and pending
  void fetchAvailableBookings() {
    // Company drivers must NEVER see open marketplace jobs. They strictly see ONLY jobs assigned to them!
    final isCompanyDriver = GetStorage().read('is_company_driver') == true;
    if (isCompanyDriver) {
      bookingsSubscription?.cancel();
      bookingsSubscription = null;
      _knownAvailableBookingIds.clear();
      _hasInitialAvailableSnapshot = false;
      isLoadingAvailableBookings.value = false;
      availableBookingsError.value = '';
      availableBookings.clear();
      updateMarkersWithBookings();
      return;
    }

    // Security check: Only verified and admin-approved drivers can receive available bookings
    if (currentDriver.value != null && !currentDriver.value!.canWork) {
      bookingsSubscription?.cancel();
      bookingsSubscription = null;
      _knownAvailableBookingIds.clear();
      _hasInitialAvailableSnapshot = false;
      isLoadingAvailableBookings.value = false;
      availableBookingsError.value = '';
      availableBookings.clear();
      updateMarkersWithBookings();
      return;
    }

    final uid = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      bookingsSubscription?.cancel();
      bookingsSubscription = null;
      isLoadingAvailableBookings.value = false;
      availableBookingsError.value = '';
      return;
    }

    isLoadingAvailableBookings.value = true;
    availableBookingsError.value = '';

    final bookingRepo = Get.find<BookingRepository>();
    bookingsSubscription?.cancel();
    bookingsSubscription = bookingRepo.getAvailableBookingsStream().listen(
      (bookings) {
        isLoadingAvailableBookings.value = false;
        availableBookingsError.value = '';
        if (kDebugMode) {
          debugPrint('[AVAILABLE BOOKINGS] Received ${bookings.length} open jobs for uid=$uid');
        }

        final isComp = GetStorage().read('is_company_driver') == true;
        if (isComp) {
          bookingsSubscription?.cancel();
          bookingsSubscription = null;
          _knownAvailableBookingIds.clear();
          _hasInitialAvailableSnapshot = false;
          availableBookings.clear();
          updateMarkersWithBookings();
          return;
        }
        if (currentDriver.value != null && !currentDriver.value!.canWork) {
          _knownAvailableBookingIds.clear();
          _hasInitialAvailableSnapshot = false;
          availableBookings.clear();
          updateMarkersWithBookings();
          return;
        }

        final incomingIds = bookings.map((b) => b.id).toSet();
        if (!_hasInitialAvailableSnapshot) {
          _knownAvailableBookingIds
            ..clear()
            ..addAll(incomingIds);
          _hasInitialAvailableSnapshot = true;
        } else {
          final newBookings = bookings.where((b) => !_knownAvailableBookingIds.contains(b.id)).toList();
          _knownAvailableBookingIds
            ..clear()
            ..addAll(incomingIds);

          if (newBookings.isNotEmpty) {
            final prefs = DriverPreferencesService.instance;
            final highValueLoads = newBookings.where((b) => b.distance >= 200 || b.price >= 500).toList();
            if (highValueLoads.isNotEmpty && prefs.highValueLoadBroadcasts.value) {
              final top = highValueLoads.first;
              prefs.triggerDispatchAlert(
                spokenMessage: 'High value long haul freight load available',
              );
              if (prefs.tripPushNotifications.value) {
                NotificationService.instance.notifyDriverAlert(
                  title: 'Priority Long-Haul Load',
                  message: '${top.cargoType} (${top.distance.toStringAsFixed(0)} km) available now.',
                  type: 'job',
                  targetId: top.id,
                  tag: 'load-${top.id}',
                );
              }
            } else {
              final top = newBookings.first;
              prefs.triggerDispatchAlert(
                spokenMessage: 'New freight load available',
              );
              if (kIsWeb && prefs.tripPushNotifications.value) {
                NotificationService.instance.notifyDriverAlert(
                  title: 'New Freight Load Available',
                  message: '${top.cargoType} (${top.distance.toStringAsFixed(0)} km) ready for pickup.',
                  type: 'job',
                  targetId: top.id,
                  tag: 'load-${top.id}',
                  showInAppBanner: false,
                );
              }
            }
          }
        }

        availableBookings.value = bookings;

        // If a pending marketplace job was selected, verify it is still present in the available bookings stream
        if (selectedBooking.value != null &&
            selectedBooking.value!.status.toLowerCase() == 'pending' &&
            activeTasks.isEmpty) {
          final stillAvailable = bookings.any((b) => b.id == selectedBooking.value!.id);
          if (!stillAvailable) {
            selectedBooking.value = null;
            polylines.clear();
            realRouteResults.clear();
          }
        }

        updateMarkersWithBookings();
        _precacheRoutesForAvailableBookings(bookings);
      },
      onError: (error, stackTrace) {
        isLoadingAvailableBookings.value = false;
        bookingsSubscription = null;
        final errStr = error.toString();
        if (errStr.contains('permission-denied')) {
          availableBookingsError.value =
              'Unable to load available jobs due to Firestore permissions. Ensure your driver verification & approval are active and Firestore rules are deployed.';
        } else {
          availableBookingsError.value = 'Unable to load nearby freight jobs right now. Please try again.';
        }
        if (kDebugMode) {
          debugPrint('[AVAILABLE BOOKINGS STREAM ERROR] $error');
        }
      },
      onDone: () {
        isLoadingAvailableBookings.value = false;
        bookingsSubscription = null;
      },
    );
  }

  /// Pre-cache routes for nearby bookings in background for instantaneous selection
  void _precacheRoutesForAvailableBookings(List<BookingModel> bookings) {
    if (currentPosition.value == null) return;
    final driverPos = currentPosition.value!;

    for (var booking in bookings.take(5)) {
      final pickup = (booking.pickupLocation != null && booking.pickupLocation!.latitude != 0)
          ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
          : driverPos;

      final dropoff = (booking.dropoffLocation != null && booking.dropoffLocation!.latitude != 0)
          ? LatLng(booking.dropoffLocation!.latitude, booking.dropoffLocation!.longitude)
          : LatLng(pickup.latitude + 0.015, pickup.longitude + 0.015);

      final waypointsList = booking.stops
          .where((s) => s['lat'] != null && s['lng'] != null)
          .map((s) => LatLng((s['lat'] as num).toDouble(), (s['lng'] as num).toDouble()))
          .toList();

      _fetchRoutePoints(driverPos, pickup);
      _fetchRoutePoints(pickup, dropoff, waypoints: waypointsList);
    }
  }

  /// Fetch Active Tasks assigned to this driver
  void fetchActiveTasks() {
    final bookingRepo = Get.find<BookingRepository>();
    activeTasksSubscription?.cancel();
    activeTasksSubscription = bookingRepo.getDriverActiveBookingsStream().listen((tasks) {
      final incomingTaskIds = tasks.map((b) => b.id).toSet();
      if (!_hasInitialActiveSnapshot) {
        _knownActiveTaskIds
          ..clear()
          ..addAll(incomingTaskIds);
        _hasInitialActiveSnapshot = true;
      } else {
        final newlyAssigned = tasks.where((b) => !_knownActiveTaskIds.contains(b.id)).toList();
        _knownActiveTaskIds
          ..clear()
          ..addAll(incomingTaskIds);

        if (newlyAssigned.isNotEmpty) {
          DriverPreferencesService.instance.triggerDispatchAlert(
            spokenMessage: 'New freight trip assigned',
          );
        }
      }

      activeTasks.value = tasks;
      if (tasks.isNotEmpty) {
        final active = tasks.first;
        final isNewTask = (selectedBooking.value?.id != active.id);
        selectedBooking.value = active;

        // ONLY draw route and fit camera bounds if it's a NEW active task or if polylines are empty
        if (isNewTask || polylines.isEmpty) {
          _drawActiveTaskRouteOnMap(active);
        }
      } else {
        // If driver previously had an active task that was completed or cancelled, clear it.
        // DO NOT wipe selectedBooking if the driver is previewing an available marketplace job!
        final wasActiveTask = selectedBooking.value != null &&
            (selectedBooking.value!.status.toLowerCase() != 'pending' ||
                (selectedBooking.value!.driverId != null && selectedBooking.value!.driverId!.isNotEmpty));
        if (wasActiveTask) {
          selectedBooking.value = null;
          polylines.clear();
          realRouteResults.clear();
        }
      }
      updateMarkersWithBookings();
    });
  }

  void _drawActiveTaskRouteOnMap(BookingModel booking) async {
    final driverPos = currentPosition.value ?? const LatLng(5.6037, -0.1870);
    final rawPickup = (booking.pickupLocation != null && booking.pickupLocation!.latitude != 0)
        ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
        : driverPos;

    LatLng pickup = rawPickup;
    if (realRouteResults.isNotEmpty) {
      final selIdx = selectedRouteOption.value.clamp(0, realRouteResults.length - 1);
      final rPoints = realRouteResults[selIdx].points;
      if (rPoints.isNotEmpty) {
        pickup = rPoints.first;
      }
    }

    if (customDriverMarkerIcon == null) {
      customDriverMarkerIcon = await _buildDriverLocationMarker();
    }

    Set<Marker> activeMarkers = {
      Marker(
        markerId: const MarkerId('driver_active_marker'),
        position: driverPos,
        rotation: currentBearing.value,
        flat: true,
        anchor: const Offset(0.5, 0.5),
        icon: customDriverMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        infoWindow: const InfoWindow(title: 'Your Location'),
      ),
      Marker(
        markerId: const MarkerId('active_pickup_marker'),
        position: pickup,
        icon: customPickupMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        anchor: pinAnchor,
        infoWindow: InfoWindow(title: 'Pickup Location', snippet: booking.pickupAddress),
      ),
    };

    markers.assignAll(activeMarkers);
    selectBookingAndDrawRoadRoute(booking);
  }

  void stopFetchingBookings() {
    bookingsSubscription?.cancel();
    bookingsSubscription = null;
    activeTasksSubscription?.cancel();
    activeTasksSubscription = null;
    _knownAvailableBookingIds.clear();
    _hasInitialAvailableSnapshot = false;
    _knownActiveTaskIds.clear();
    _hasInitialActiveSnapshot = false;
    availableBookings.clear();
    isLoadingAvailableBookings.value = false;
    availableBookingsError.value = '';
    activeTasks.clear();
    selectedBooking.value = null;
    polylines.clear();
    isNavigating.value = false;
    try {
      flutterTts.stop();
    } catch (_) {}
    updateMarkersWithBookings();
  }

  /// Accept a Delivery Task
  Future<void> acceptBooking(BookingModel booking) async {
    // Security Guard 1: Driver must be verified & admin approved
    if (currentDriver.value != null && !currentDriver.value!.canWork) {
      DriverPreferencesService.instance.triggerHaptic(vibrate: true);
      final isRejected = currentDriver.value!.adminApprovalStatus.toLowerCase() == 'rejected';
      Get.snackbar(
        isRejected ? 'Application Declined' : 'Verification Required',
        isRejected
            ? 'Your account was declined: ${currentDriver.value!.adminRejectionReason}'
            : 'Admin approval is required before you can accept freight bookings.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade900,
        colorText: Colors.white,
      );
      return;
    }

    // Security Guard 2: Individual drivers handling an active task cannot accept new jobs!
    final isBusiness = currentDriver.value?.isBusiness ?? false;
    if (!isBusiness && activeTasks.isNotEmpty) {
      DriverPreferencesService.instance.triggerHaptic(vibrate: true);
      Get.snackbar(
        'Active Job In Progress',
        'You cannot accept new freight jobs while currently handling an active shipment. Please complete your current task first.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.orange.shade900,
        colorText: Colors.white,
        duration: const Duration(seconds: 4),
      );
      return;
    }

    // For Corporate Fleet / Business Accounts, open the fleet assignment sheet
    if (isBusiness) {
      if (Get.context != null) {
        FleetJobAssignmentSheet.show(Get.context!, booking);
        return;
      }
    }

    try {
      DriverPreferencesService.instance.triggerHaptic(heavy: true);
      AvailLoaders.showLoading('Accepting freight job...');

      final authRepo = Get.find<AuthenticationRepository>();
      final bookingRepo = Get.find<BookingRepository>();
      final driverId = authRepo.authUser?.uid;

      if (driverId == null) {
        AvailLoaders.hideLoading();
        AvailLoaders.showToast(
          message: 'Please sign in to accept freight jobs',
          icon: Iconsax.warning_2,
          iconColor: Colors.amber,
        );
        return;
      }

      // Check if Driver has pending platform commission fee from previous cash trip
      final driverDoc = await FirebaseFirestore.instance.collection('drivers').doc(driverId).get();
      final driverData = driverDoc.data() ?? {};
      final double commissionOwed = (driverData['commissionOwed'] as num?)?.toDouble() ?? 0.0;

      if (commissionOwed > 0) {
        AvailLoaders.hideLoading();
        if (Get.context != null) {
          _showPendingCommissionDialog(Get.context!, commissionOwed);
        }
        return;
      }

      final driver = await authRepo.fetchDriverDetails();

      if (driver != null && (!driver.isVerified || !driver.isApprovedByAdmin)) {
        AvailLoaders.hideLoading();
        AvailLoaders.showToast(
          message: driver.isVerified
              ? 'Awaiting admin approval to accept jobs'
              : 'Complete identity verification to accept jobs',
          icon: Iconsax.shield_security,
          iconColor: Colors.amber,
          duration: const Duration(seconds: 3),
        );
        return;
      }

      final String profilePic = (driver?.profilePicture ?? '').trim();

      await bookingRepo.acceptBooking(
        booking,
        driverId,
        driver?.fullName ?? 'Driver',
        driver?.phoneNumber ?? '',
        driver?.licensePlate ?? 'N/A',
        driver?.vehicleModel ?? driver?.vehicleType ?? 'Truck',
        rating: driver?.rating ?? 5.0,
        driverImage: profilePic,
      );

      // Instantly trigger ActiveJobsController to load accepted job
      if (Get.isRegistered<ActiveJobsController>()) {
        Get.find<ActiveJobsController>().fetchActiveJobs();
      }

      AvailLoaders.hideLoading();

      selectedBooking.value = booking;
      _drawActiveTaskRouteOnMap(booking);
      isNavigating.value = false;

      // Announce the accepted job clearly via voice navigation without prematurely cutting it off
      speakInstruction('Job accepted. Loading pickup route.');

      if (Get.context != null) {
        _showJobAcceptedChatPrompt(Get.context!, booking);
      } else {
        AvailLoaders.showToast(
          message: 'Job Accepted! Trip chat with shipper is now live.',
          icon: Icons.check_circle_rounded,
          iconColor: const Color(0xFF16A34A),
        );
      }
    } catch (e) {
      AvailLoaders.hideLoading();
      AvailLoaders.showToast(
        message: 'Could not accept job. Please try again.',
        icon: Icons.error_outline_rounded,
        iconColor: Colors.redAccent,
      );
    } finally {
      AvailLoaders.hideLoading();
    }
  }

  void _showJobAcceptedChatPrompt(BuildContext context, BookingModel booking) {
    final shipperName =
        booking.senderName.isNotEmpty ? booking.senderName : 'Shipper';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 18),
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Freight Job Confirmed! 🚚',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  fontFamily: 'Poppins',
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'A private trip chat channel with $shipperName is now active. Send a quick message or voice note to coordinate pickup.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color:
                      isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        startInAppNavigation(booking);
                      },
                      icon: const Icon(Iconsax.routing,
                          size: 18, color: Color(0xFF0284C7)),
                      label: Text(
                        'Start 3D Nav',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        side: BorderSide(
                          color: isDark
                              ? const Color(0xFF334155)
                              : Colors.grey.shade300,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Get.to(() => TripChatScreen(booking: booking));
                      },
                      icon: const Icon(Iconsax.messages_2,
                          size: 18, color: Colors.black),
                      label: Text(
                        'Chat with $shipperName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: Colors.black,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AvailColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        elevation: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPendingCommissionDialog(BuildContext context, double owedAmount) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Iconsax.warning_2, color: Colors.red, size: 24),
            SizedBox(width: 8),
            Text('Pending Platform Fee', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You have a pending platform commission fee of ${AvailFormatter.formatCurrency(owedAmount)} from a previous cash trip.',
              style: const TextStyle(fontSize: 13, color: Colors.black87),
            ),
            const SizedBox(height: 10),
            const Text(
              'Please settle your fee via Mobile Money on the Earnings & Wallet tab to continue accepting new freight jobs.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (Get.isRegistered<DriverNavigationMenuController>()) {
                Get.find<DriverNavigationMenuController>().selectedIndex.value = 2; // Jump to Earnings & Wallet tab!
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF59E0B),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Pay Fee Now', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  /// Update Markers on Google Map with Midpoint Route Callout Badges
  Future<void> updateMarkersWithBookings() async {
    final Map<String, Marker> newMarkers = {};
    final isCompanyDriver = GetStorage().read('is_company_driver') == true;
    final isBusiness = !isCompanyDriver && (currentDriver.value?.isBusiness ?? false);

    // Company drivers must never hold open marketplace bookings
    if (isCompanyDriver && availableBookings.isNotEmpty) {
      availableBookings.clear();
    }

    // Lock selectedBooking to active task for solo/company drivers (Business Owners manage multiple trucks)
    if (activeTasks.isNotEmpty && !isBusiness) {
      if (selectedBooking.value == null || !activeTasks.any((t) => t.id == selectedBooking.value!.id)) {
        selectedBooking.value = activeTasks.first;
      }
    } else if (isCompanyDriver) {
      selectedBooking.value = null;
    }

    // 1. Live Fleet Truck Markers for Business Owner OR Single Driver Marker for Solo / Company Driver
    if (isBusiness) {
      for (final entry in liveFleetTrucks.entries) {
        final truckKey = entry.key;
        final data = entry.value;
        final lat = (data['lat'] as num?)?.toDouble();
        final lng = (data['lng'] as num?)?.toDouble();
        if (lat == null || lng == null || lat == 0 || lng == 0) continue;

        final heading = (data['heading'] as num?)?.toDouble() ??
            (data['bearing'] as num?)?.toDouble() ??
            0.0;
        final plate = (data['licensePlate'] ?? '').toString().trim();
        final truckName = (data['truckName'] ?? 'Fleet Truck').toString().trim();
        final driverName = (data['driverName'] ?? 'Driver').toString().trim();
        final activeBookingId = (data['activeBookingId'] ?? '').toString().trim();
        final isOnTrip = activeBookingId.isNotEmpty ||
            (data['status']?.toString().toLowerCase() == 'busy') ||
            activeTasks.any((b) => b.assignedTruckId == truckKey);

        final markerLabel = plate.isNotEmpty ? plate : truckName;
        final truckIcon = await getCachedTopDownTruckMarker(
          containerColor: const Color(0xFF0F172A),
          cabColor: isOnTrip ? const Color(0xFF0088FF) : const Color(0xFF10B981),
          label: markerLabel,
        );

        newMarkers['fleet_truck_$truckKey'] = Marker(
          markerId: MarkerId('fleet_truck_$truckKey'),
          position: LatLng(lat, lng),
          rotation: heading,
          flat: true,
          anchor: const Offset(0.5, 0.5),
          zIndexInt: 10,
          infoWindow: InfoWindow(
            title: '🚛 ${plate.isNotEmpty ? plate : truckName} (${isOnTrip ? "ON TRIP" : "AVAILABLE"})',
            snippet: '$driverName • Tap for live details',
          ),
          icon: truckIcon,
          onTap: () => showFleetTruckDetailsSheet(truckKey, data),
        );
      }
    } else if (currentPosition.value != null) {
      if (customDriverMarkerIcon == null) {
        customDriverMarkerIcon = await _buildDriverLocationMarker();
      }
      newMarkers['driver_marker'] = Marker(
        markerId: const MarkerId('driver_marker'),
        position: currentPosition.value!,
        rotation: currentBearing.value,
        flat: true,
        anchor: const Offset(0.5, 0.5),
        infoWindow: const InfoWindow(title: 'You are here'),
        icon: customDriverMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      );
    }

    // 2. COMPANY DRIVER: Strictly show ONLY their assigned job(s) and NEVER any marketplace jobs
    if (isCompanyDriver) {
      if (activeTasks.isNotEmpty) {
        final booking = selectedBooking.value ?? activeTasks.first;
        final LatLng rawPickup = (booking.pickupLocation != null && booking.pickupLocation!.latitude != 0)
            ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
            : (currentPosition.value ?? const LatLng(5.6037, -0.1870));

        final LatLng rawDropoff = (booking.dropoffLocation != null && booking.dropoffLocation!.latitude != 0)
            ? LatLng(booking.dropoffLocation!.latitude, booking.dropoffLocation!.longitude)
            : LatLng(rawPickup.latitude + 0.015, rawPickup.longitude + 0.015);

        // Snap Pickup & Dropoff markers to the exact endpoints of the calculated road route
        LatLng pickup = rawPickup;
        LatLng dropoff = rawDropoff;
        if (realRouteResults.isNotEmpty) {
          final selIdx = selectedRouteOption.value.clamp(0, realRouteResults.length - 1);
          final rPoints = realRouteResults[selIdx].points;
          if (rPoints.isNotEmpty) {
            pickup = rPoints.first;
            dropoff = rPoints.last;
          }
        }

        newMarkers['${booking.id}_pickup'] = Marker(
          markerId: MarkerId('${booking.id}_pickup'),
          position: pickup,
          infoWindow: InfoWindow(title: 'Pickup: ${booking.pickupAddress}'),
          icon: customPickupMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
          anchor: pinAnchor,
        );

        newMarkers['${booking.id}_dropoff'] = Marker(
          markerId: MarkerId('${booking.id}_dropoff'),
          position: dropoff,
          infoWindow: InfoWindow(title: 'Dropoff: ${booking.dropoffAddress}'),
          icon: customDropoffMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          anchor: pinAnchor,
        );

        // Add intermediate stops if present, snapped directly to the road route polyline
        for (int sIdx = 0; sIdx < booking.stops.length; sIdx++) {
          final stop = booking.stops[sIdx];
          if (stop['lat'] != null && stop['lng'] != null) {
            final rawStopPos = LatLng((stop['lat'] as num).toDouble(), (stop['lng'] as num).toDouble());
            LatLng stopPos = rawStopPos;
            if (realRouteResults.isNotEmpty) {
              final selIdx = selectedRouteOption.value.clamp(0, realRouteResults.length - 1);
              final rPoints = realRouteResults[selIdx].points;
              if (rPoints.length >= 2) {
                stopPos = _findClosestPointOnPolyline(rawStopPos, rPoints);
              }
            }
            final stopIcon = await buildStopMarkerIcon(sIdx + 1);
            newMarkers['${booking.id}_stop_$sIdx'] = Marker(
              markerId: MarkerId('${booking.id}_stop_$sIdx'),
              position: stopPos,
              infoWindow: InfoWindow(title: 'Stop ${sIdx + 1}: ${stop['address'] ?? ''}'),
              icon: stopIcon,
              anchor: pinAnchor,
            );
          }
        }

        // Add Google Maps Style Midpoint Floating Callout Badges on the Map
        for (int i = 0; i < realRouteResults.length; i++) {
          final route = realRouteResults[i];
          final isSelected = (i == selectedRouteOption.value);
          final subText = isSelected ? (i == 0 ? 'Fastest' : 'Active') : '+${(route.trafficDelaySeconds / 60).round()}m';

          final badgeIcon = await _buildRouteCalloutBadge(
            timeText: route.durationInTrafficText,
            subText: subText,
            isSelected: isSelected,
            trafficColor: route.trafficColor,
          );

          newMarkers['route_badge_$i'] = Marker(
            markerId: MarkerId('route_badge_$i'),
            position: route.midpoint,
            icon: badgeIcon,
            anchor: const Offset(0.5, 0.5),
            onTap: () => selectRouteOption(i),
          );
        }

        // Additional assigned tasks for this company driver (if multiple assigned)
        for (final otherJob in activeTasks) {
          if (otherJob.id == booking.id) continue;
          final LatLng otherPos = (otherJob.pickupLocation != null && otherJob.pickupLocation!.latitude != 0)
              ? LatLng(otherJob.pickupLocation!.latitude, otherJob.pickupLocation!.longitude)
              : (currentPosition.value ?? const LatLng(5.6037, -0.1870));

          newMarkers['assigned_${otherJob.id}'] = Marker(
            markerId: MarkerId('assigned_${otherJob.id}'),
            position: otherPos,
            infoWindow: InfoWindow(
              title: 'Assigned: ${otherJob.truckType.toUpperCase()} Job',
              snippet: '${otherJob.weight}kg • Tap to view route',
            ),
            icon: customJobMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
            anchor: pinAnchor,
            onTap: () {
              selectBookingAndDrawRoadRoute(otherJob);
            },
          );
        }
      } else {
        // No assigned jobs: company driver sees NO jobs on map
        selectedBooking.value = null;
        polylines.clear();
        realRouteResults.clear();
      }

      markers.assignAll(newMarkers.values);
      return;
    }

    // 3. IF A JOB IS SELECTED (Regular / Owner Driver): Show Selected Pickup, Dropoff & Route Callout Badges
    if (selectedBooking.value != null) {
      final booking = selectedBooking.value!;
      final LatLng rawPickup = (booking.pickupLocation != null && booking.pickupLocation!.latitude != 0)
          ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
          : (currentPosition.value ?? const LatLng(5.6037, -0.1870));

      final LatLng rawDropoff = (booking.dropoffLocation != null && booking.dropoffLocation!.latitude != 0)
          ? LatLng(booking.dropoffLocation!.latitude, booking.dropoffLocation!.longitude)
          : LatLng(rawPickup.latitude + 0.015, rawPickup.longitude + 0.015);

      // Snap Pickup & Dropoff markers to the exact endpoints of the calculated road route
      LatLng pickup = rawPickup;
      LatLng dropoff = rawDropoff;
      if (realRouteResults.isNotEmpty) {
        final selIdx = selectedRouteOption.value.clamp(0, realRouteResults.length - 1);
        final rPoints = realRouteResults[selIdx].points;
        if (rPoints.isNotEmpty) {
          pickup = rPoints.first;
          dropoff = rPoints.last;
        }
      }

      newMarkers['${booking.id}_pickup'] = Marker(
        markerId: MarkerId('${booking.id}_pickup'),
        position: pickup,
        infoWindow: InfoWindow(title: 'Pickup: ${booking.pickupAddress}'),
        icon: customPickupMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        anchor: pinAnchor,
      );

      newMarkers['${booking.id}_dropoff'] = Marker(
        markerId: MarkerId('${booking.id}_dropoff'),
        position: dropoff,
        infoWindow: InfoWindow(title: 'Dropoff: ${booking.dropoffAddress}'),
        icon: customDropoffMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        anchor: pinAnchor,
      );

      // Add intermediate stops if present, snapped directly to the road route polyline
      for (int sIdx = 0; sIdx < booking.stops.length; sIdx++) {
        final stop = booking.stops[sIdx];
        if (stop['lat'] != null && stop['lng'] != null) {
          final rawStopPos = LatLng((stop['lat'] as num).toDouble(), (stop['lng'] as num).toDouble());
          LatLng stopPos = rawStopPos;
          if (realRouteResults.isNotEmpty) {
            final selIdx = selectedRouteOption.value.clamp(0, realRouteResults.length - 1);
            final rPoints = realRouteResults[selIdx].points;
            if (rPoints.length >= 2) {
              stopPos = _findClosestPointOnPolyline(rawStopPos, rPoints);
            }
          }
          final stopIcon = await buildStopMarkerIcon(sIdx + 1);
          newMarkers['${booking.id}_stop_$sIdx'] = Marker(
            markerId: MarkerId('${booking.id}_stop_$sIdx'),
            position: stopPos,
            infoWindow: InfoWindow(title: 'Stop ${sIdx + 1}: ${stop['address'] ?? ''}'),
            icon: stopIcon,
            anchor: pinAnchor,
          );
        }
      }

      // Add Google Maps Style Midpoint Floating Callout Badges on the Map
      for (int i = 0; i < realRouteResults.length; i++) {
        final route = realRouteResults[i];
        final isSelected = (i == selectedRouteOption.value);
        final subText = isSelected ? (i == 0 ? 'Fastest' : 'Active') : '+${(route.trafficDelaySeconds / 60).round()}m';

        final badgeIcon = await _buildRouteCalloutBadge(
          timeText: route.durationInTrafficText,
          subText: subText,
          isSelected: isSelected,
          trafficColor: route.trafficColor,
        );

        newMarkers['route_badge_$i'] = Marker(
          markerId: MarkerId('route_badge_$i'),
          position: route.midpoint,
          icon: badgeIcon,
          anchor: const Offset(0.5, 0.5),
          onTap: () => selectRouteOption(i),
        );
      }

      markers.assignAll(newMarkers.values);
      return;
    }

    // 4. IF NO JOB IS SELECTED (Regular / Owner Driver): Show Available Job Pin Markers
    final markerIcon = customJobMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);

    for (var booking in availableBookings) {
      final LatLng pos = (booking.pickupLocation != null && booking.pickupLocation!.latitude != 0)
          ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
          : (currentPosition.value ?? const LatLng(5.6037, -0.1870));

      newMarkers[booking.id] = Marker(
        markerId: MarkerId(booking.id),
        position: pos,
        infoWindow: InfoWindow(
          title: '${booking.truckType.toUpperCase()} Job',
          snippet: '${booking.weight}kg • ${AvailFormatter.formatCurrency(booking.price)}',
        ),
        icon: markerIcon,
        anchor: pinAnchor,
        onTap: () {
          selectBookingAndDrawRoadRoute(booking);
        },
      );
    }

    markers.assignAll(newMarkers.values);
  }

  String _getCacheKey(LatLng origin, LatLng destination, [List<LatLng> waypoints = const []]) {
    return WebRoadRoutingHelper.buildCacheKey(origin, destination, waypoints);
  }

  /// Finds the closest projected point on a polyline for a given target coordinate
  LatLng _findClosestPointOnPolyline(LatLng target, List<LatLng> polyline) {
    if (polyline.isEmpty) return target;
    if (polyline.length == 1) return polyline.first;

    double minDist = double.infinity;
    LatLng closest = polyline.first;

    for (int i = 0; i < polyline.length - 1; i++) {
      final proj = _projectPointOntoSegment(target, polyline[i], polyline[i + 1]);
      final d = Geolocator.distanceBetween(
        target.latitude, target.longitude,
        proj.latitude, proj.longitude,
      );
      if (d < minDist) {
        minDist = d;
        closest = proj;
      }
    }
    return minDist <= 250.0 ? closest : target;
  }

  /// Calculates perpendicular projection of point P onto segment AB
  LatLng _projectPointOntoSegment(LatLng P, LatLng A, LatLng B) {
    final double ax = A.longitude;
    final double ay = A.latitude;
    final double bx = B.longitude;
    final double by = B.latitude;
    final double px = P.longitude;
    final double py = P.latitude;

    final double dx = bx - ax;
    final double dy = by - ay;

    if (dx == 0 && dy == 0) return A;

    final double t = ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy);
    final double clampedT = t.clamp(0.0, 1.0);

    return LatLng(ay + clampedT * dy, ax + clampedT * dx);
  }

  /// Calculates minimum perpendicular distance from driverPos to route line
  double _getPerpendicularDistanceToRoute(LatLng driverPos, List<LatLng> route) {
    if (route.length < 2) return double.infinity;

    double minDist = double.infinity;
    for (int i = 0; i < route.length - 1; i++) {
      final projected = _projectPointOntoSegment(driverPos, route[i], route[i + 1]);
      final dist = Geolocator.distanceBetween(
        driverPos.latitude, driverPos.longitude,
        projected.latitude, projected.longitude,
      );
      if (dist < minDist) {
        minDist = dist;
      }
    }
    return minDist;
  }

  /// Smart Snap-To-Road Approach Points (Follows exact road geometry, never cuts through buildings)
  List<LatLng> _getSmartApproachPoints(BookingModel booking, LatLng driverPos, LatLng pickup, [List<LatLng>? fallbackPoints]) {
    final cached = (fallbackPoints != null && fallbackPoints.length >= 2)
        ? fallbackPoints
        : (_lastApproachRoutePointsByBookingId[booking.id] ?? _lastApproachRoutePoints);
    if (cached.length >= 2) {
      int bestSegmentIndex = 0;
      double minPerpDist = double.infinity;
      LatLng bestSnapPoint = cached.first;

      for (int i = 0; i < cached.length - 1; i++) {
        final projected = _projectPointOntoSegment(driverPos, cached[i], cached[i + 1]);
        final dist = Geolocator.distanceBetween(
          driverPos.latitude, driverPos.longitude,
          projected.latitude, projected.longitude,
        );
        if (dist < minPerpDist) {
          minPerpDist = dist;
          bestSegmentIndex = i;
          bestSnapPoint = projected;
        }
      }

      // If driver is actively driving on or along the road route (<= 35m)
      if (minPerpDist <= 35.0) {
        final remaining = cached.sublist(bestSegmentIndex + 1);
        if (remaining.isNotEmpty) {
          return [driverPos, bestSnapPoint, ...remaining];
        }
        return [driverPos, bestSnapPoint, cached.last];
      }

      // If driver is in a parking spot or diverted, keep the full road route from cached
      return [driverPos, ...cached];
    }
    return [driverPos, pickup];
  }

  List<LatLng> _generateCurvedRoadWaypoints(
    LatLng start,
    LatLng end, [
    List<LatLng> waypoints = const [],
  ]) {
    return WebRoadRoutingHelper.generateMultiStopCurvedWaypoints(
      start,
      end,
      waypoints,
    );
  }

  /// Fast helper to fetch REAL driving route points along streets with caching
  Future<List<LatLng>> _fetchRoutePoints(
    LatLng origin,
    LatLng destination, {
    List<LatLng> waypoints = const [],
    String? bookingId,
  }) async {
    final cacheKey = _getCacheKey(origin, destination, waypoints);
    if (_routeCache.containsKey(cacheKey) && _routeCache[cacheKey]!.isNotEmpty) {
      final points = _routeCache[cacheKey]!;
      if (bookingId != null && points.length > 2) {
        _lastApproachRoutePointsByBookingId[bookingId] = points;
      }
      _lastApproachRoutePoints = points;
      return points;
    }

    if (kIsWeb) {
      final webPoints = await WebRoadRoutingHelper.fetchRoadPolylinePoints(
        origin: origin,
        destination: destination,
        waypoints: waypoints,
      );
      if (webPoints.length >= 2) {
        _routeCache[cacheKey] = webPoints;
        if (bookingId != null && webPoints.length > 2) {
          _lastApproachRoutePointsByBookingId[bookingId] = webPoints;
        }
        _lastApproachRoutePoints = webPoints;
        return webPoints;
      }

      final fallbackCurvedPoints = _generateCurvedRoadWaypoints(origin, destination, waypoints);
      _routeCache[cacheKey] = fallbackCurvedPoints;
      if (bookingId != null) {
        _lastApproachRoutePointsByBookingId[bookingId] = fallbackCurvedPoints;
      }
      _lastApproachRoutePoints = fallbackCurvedPoints;
      return fallbackCurvedPoints;
    }

    final sb = StringBuffer(
      'https://maps.googleapis.com/maps/api/directions/json'
      '?origin=${origin.latitude},${origin.longitude}'
      '&destination=${destination.latitude},${destination.longitude}'
      '&mode=driving'
      '&departure_time=now',
    );
    if (waypoints.isNotEmpty) {
      sb.write('&waypoints=optimize:false|');
      for (int i = 0; i < waypoints.length; i++) {
        sb.write('${waypoints[i].latitude},${waypoints[i].longitude}');
        if (i < waypoints.length - 1) sb.write('|');
      }
    }
    sb.write('&key=${APIConstants.googleMapsAPIKey}');
    final url = Uri.parse(sb.toString());

    try {
      final response = await http.get(url).timeout(const Duration(seconds: 4));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'OK' && data['routes'] != null && (data['routes'] as List).isNotEmpty) {
          final encodedPoints = data['routes'][0]['overview_polyline']['points'] as String;
          final PolylinePoints polylinePoints = PolylinePoints();
          final decodedPoints = polylinePoints.decodePolyline(encodedPoints);
          final roadPoints = decodedPoints.map((p) => LatLng(p.latitude, p.longitude)).toList();

          if (roadPoints.isNotEmpty) {
            WebRoadRoutingHelper.snapEndpoints(roadPoints, origin, destination);
            _routeCache[cacheKey] = roadPoints;
            if (bookingId != null && roadPoints.length > 2) {
              _lastApproachRoutePointsByBookingId[bookingId] = roadPoints;
            }
            _lastApproachRoutePoints = roadPoints;
            return roadPoints;
          }
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Offline/Network Note: $e');
      }
    }

    final osrmPoints = await WebRoadRoutingHelper.fetchRoadPolylinePoints(
      origin: origin,
      destination: destination,
      waypoints: waypoints,
    );
    if (osrmPoints.length >= 2) {
      _routeCache[cacheKey] = osrmPoints;
      if (bookingId != null && osrmPoints.length > 2) {
        _lastApproachRoutePointsByBookingId[bookingId] = osrmPoints;
      }
      _lastApproachRoutePoints = osrmPoints;
      return osrmPoints;
    }

    if (bookingId != null && _lastApproachRoutePointsByBookingId.containsKey(bookingId)) {
      return _lastApproachRoutePointsByBookingId[bookingId]!;
    }
    if (_lastApproachRoutePoints.isNotEmpty) {
      return _lastApproachRoutePoints;
    }

    // OFFLINE CURVED ROAD FALLBACK (Multi-stop Bezier Curve)
    final fallbackCurvedPoints = _generateCurvedRoadWaypoints(origin, destination, waypoints);
    _routeCache[cacheKey] = fallbackCurvedPoints;
    if (bookingId != null) {
      _lastApproachRoutePointsByBookingId[bookingId] = fallbackCurvedPoints;
    }
    _lastApproachRoutePoints = fallbackCurvedPoints;
    return fallbackCurvedPoints;
  }

  /// Select Job & Draw Real Google Maps Directions with LIVE Traffic Data & Alternatives
  Future<void> selectBookingAndDrawRoadRoute(BookingModel booking, [DraggableScrollableController? sheetController]) async {
    DriverPreferencesService.instance.triggerHaptic(selection: true);
    _lastSelectionTime = DateTime.now();
    selectedBooking.value = booking;

    if (sheetController != null && sheetController.isAttached) {
      sheetController.animateTo(
        0.22,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }

    final driverPos = currentPosition.value ?? const LatLng(5.6037, -0.1870);

    final LatLng pickup = (booking.pickupLocation != null && booking.pickupLocation!.latitude != 0)
        ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
        : driverPos;

    final LatLng dropoff = (booking.dropoffLocation != null && booking.dropoffLocation!.latitude != 0)
        ? LatLng(booking.dropoffLocation!.latitude, booking.dropoffLocation!.longitude)
        : LatLng(pickup.latitude + 0.015, pickup.longitude + 0.015);

    final List<LatLng> waypointsList = booking.stops
        .where((s) => s['lat'] != null && s['lng'] != null)
        .map((s) => LatLng((s['lat'] as num).toDouble(), (s['lng'] as num).toDouble()))
        .toList();

    isFetchingRoute.value = true;
    updateMarkersWithBookings();
    polylines.clear();

    try {
      // 1. Fetch Cargo Route & Approach Route concurrently for optimal network speed
      final cargoFuture = fetchRealGoogleDirectionsWithTraffic(
        origin: pickup,
        destination: dropoff,
        waypoints: waypointsList,
        includeAlternatives: true,
      );
      final approachFuture = fetchRealGoogleDirectionsWithTraffic(
        origin: driverPos,
        destination: pickup,
        includeAlternatives: false,
      );

      final results = await Future.wait([cargoFuture, approachFuture]);
      final realDirections = results[0];
      final approachDirections = results[1];

      // Exact snapped road endpoints from calculated route
      final LatLng snappedPickup = realDirections.isNotEmpty ? realDirections.first.points.first : pickup;
      final LatLng snappedDropoff = realDirections.isNotEmpty ? realDirections.first.points.last : dropoff;

      final List<LatLng> driverToPickupRoad;
      if (approachDirections.isNotEmpty) {
        driverToPickupRoad = approachDirections.first.points;
        if (driverToPickupRoad.isNotEmpty) {
          driverToPickupRoad[driverToPickupRoad.length - 1] = snappedPickup;
        }
        _lastApproachRoutePointsByBookingId[booking.id] = driverToPickupRoad;
        _lastApproachNavStepsByBookingId[booking.id] = approachDirections.first.navSteps;
      } else {
        driverToPickupRoad = await _fetchRoutePoints(driverPos, snappedPickup, bookingId: booking.id);
      }

      if (realDirections.isNotEmpty) {
        realRouteResults.value = realDirections;
        selectedRouteOption.value = 0;

        _updateMultiRoutePolylinesAndInfo(
          booking: booking,
          driverPos: driverPos,
          pickup: snappedPickup,
          dropoff: snappedDropoff,
          rawPickup: pickup,
          rawDropoff: dropoff,
          driverToPickupPoints: driverToPickupRoad,
          realRoutes: realDirections,
        );
      } else {
        // Fallback
        final fallbackPickupDropoff = await _fetchRoutePoints(
          pickup,
          dropoff,
          waypoints: waypointsList,
          bookingId: booking.id,
        );
        final LatLng fallbackSnappedPickup = fallbackPickupDropoff.isNotEmpty ? fallbackPickupDropoff.first : pickup;
        final LatLng fallbackSnappedDropoff = fallbackPickupDropoff.isNotEmpty ? fallbackPickupDropoff.last : dropoff;
        _updateRoutePolylinesAndInfo(
          booking,
          driverPos,
          fallbackSnappedPickup,
          fallbackSnappedDropoff,
          driverToPickupRoad,
          fallbackPickupDropoff,
          rawPickup: pickup,
          rawDropoff: dropoff,
        );
      }
    } catch (_) {
      // Offline / Network Fallback: Generate curved road fallback polylines so route is never blank
      final fallbackCargo = await _fetchRoutePoints(
        pickup,
        dropoff,
        waypoints: waypointsList,
        bookingId: booking.id,
      );
      final LatLng fallbackSnappedPickup = fallbackCargo.isNotEmpty ? fallbackCargo.first : pickup;
      final LatLng fallbackSnappedDropoff = fallbackCargo.isNotEmpty ? fallbackCargo.last : dropoff;
      final fallbackApproach = await _fetchRoutePoints(driverPos, fallbackSnappedPickup, bookingId: booking.id);
      _updateRoutePolylinesAndInfo(
        booking,
        driverPos,
        fallbackSnappedPickup,
        fallbackSnappedDropoff,
        fallbackApproach,
        fallbackCargo,
        rawPickup: pickup,
        rawDropoff: dropoff,
      );
    } finally {
      isFetchingRoute.value = false;
    }
  }

  /// Render Multi-Layered Primary & Alternative Route Polylines SEGMENTED BY TRAFFIC (Just Like Native Google Maps!)
  /// Ensures the active Driver -> Pickup route always sits ON TOP during approach phase
  void _updateMultiRoutePolylinesAndInfo({
    required BookingModel booking,
    required LatLng driverPos,
    required LatLng pickup,
    required LatLng dropoff,
    LatLng? rawPickup,
    LatLng? rawDropoff,
    required List<LatLng> driverToPickupPoints,
    required List<RealRouteResult> realRoutes,
    bool updateCamera = true,
  }) {
    if (realRoutes.isEmpty) return;

    final selectedIndex = selectedRouteOption.value.clamp(0, realRoutes.length - 1);
    final activeRoute = realRoutes[selectedIndex];

    routeDistance.value = activeRoute.distanceText;
    routeDuration.value = activeRoute.durationInTrafficText;
    trafficCondition.value = activeRoute.trafficStatus;

    final newPolylines = <Polyline>{};
    final normStatus = _normalizeTaskStatus(booking.status);
    final isHeadingToPickup = (normStatus == 'en_route_pickup' || normStatus == 'arrived_pickup');

    final List<LatLng> approachPoints = (driverToPickupPoints.length >= 2)
        ? driverToPickupPoints
        : _getSmartApproachPoints(booking, driverPos, pickup);

    // 1. Driver -> Pickup Approach Segment (High-Precision Navigation Indigo/Cyan)
    // When driver is heading to pickup, the Pickup Approach Route MUST sit ON TOP (zIndex 25/26) of the Cargo Route!
    if (approachPoints.length >= 2) {
      final pickupCasingZ = isHeadingToPickup ? 25 : 3;
      final pickupLineZ = isHeadingToPickup ? 26 : 4;

      // Clean, elegant casing (thin outline for contrast against street map)
      newPolylines.add(
        Polyline(
          polylineId: PolylineId('casing_driver_pickup_${booking.id}'),
          points: approachPoints,
          color: isHeadingToPickup ? const Color(0xFF0F172A) : const Color(0xFF0F172A).withValues(alpha: 0.6),
          width: isHeadingToPickup ? 8 : 6,
          zIndex: pickupCasingZ,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ),
      );
      // Crisp inner driving route
      newPolylines.add(
        Polyline(
          polylineId: PolylineId('driver_pickup_${booking.id}'),
          points: approachPoints,
          color: isHeadingToPickup ? const Color(0xFF2563EB) : const Color(0xFF38BDF8), // Royal Blue when active, Sky Blue otherwise
          width: isHeadingToPickup ? 5 : 4,
          zIndex: pickupLineZ,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ),
      );
    }

    // 2. Off-road dashed gate / walking access lines for properties set back from the road (Uber-Style)
    if (rawPickup != null) {
      final double distToRawPickup = Geolocator.distanceBetween(
        pickup.latitude, pickup.longitude,
        rawPickup.latitude, rawPickup.longitude,
      );
      if (distToRawPickup > 12.0) {
        newPolylines.add(
          Polyline(
            polylineId: PolylineId('pickup_access_${booking.id}'),
            points: [pickup, rawPickup],
            color: const Color(0xFF10B981).withValues(alpha: 0.70),
            width: 3,
            patterns: [PatternItem.dash(10), PatternItem.gap(6)],
            startCap: Cap.roundCap,
            endCap: Cap.roundCap,
            zIndex: 10,
          ),
        );
      }
    }

    if (rawDropoff != null) {
      final double distToRawDropoff = Geolocator.distanceBetween(
        dropoff.latitude, dropoff.longitude,
        rawDropoff.latitude, rawDropoff.longitude,
      );
      if (distToRawDropoff > 12.0) {
        newPolylines.add(
          Polyline(
            polylineId: PolylineId('dropoff_access_${booking.id}'),
            points: [dropoff, rawDropoff],
            color: const Color(0xFFEF4444).withValues(alpha: 0.70),
            width: 3,
            patterns: [PatternItem.dash(10), PatternItem.gap(6)],
            startCap: Cap.roundCap,
            endCap: Cap.roundCap,
            zIndex: 10,
          ),
        );
      }
    }

    // 3. Render Selected Cargo Route (Pickup -> Dropoff) SEGMENTED BY TRAFFIC IN PIECES
    // When heading to pickup, Cargo Route zIndex is 5/6+s (drawn BELOW active pickup approach route).
    // When in transit, Cargo Route zIndex is 25/26+s (drawn ON TOP as primary active route).
    final cargoCasingZ = isHeadingToPickup ? 5 : 25;
    final cargoSegmentBaseZ = isHeadingToPickup ? 6 : 26;

    for (int i = 0; i < realRoutes.length; i++) {
      final route = realRoutes[i];
      final isSelected = (i == selectedIndex);

      if (isSelected) {
        // Continuous Dark Casing Border Outline along whole route (#0F172A)
        newPolylines.add(
          Polyline(
            polylineId: PolylineId('casing_real_route_$i'),
            points: route.points,
            color: const Color(0xFF0F172A),
            width: isHeadingToPickup ? 6 : 8,
            zIndex: cargoCasingZ,
            jointType: JointType.round,
            startCap: Cap.roundCap,
            endCap: Cap.roundCap,
          ),
        );

        // Render EACH Step Segment in its OWN Live Traffic Color
        for (int s = 0; s < route.stepSegments.length; s++) {
          final seg = route.stepSegments[s];
          if (seg.points.length >= 2) {
            newPolylines.add(
              Polyline(
                polylineId: PolylineId('active_segment_${i}_$s'),
                points: seg.points,
                color: isHeadingToPickup ? seg.color.withValues(alpha: 0.85) : seg.color,
                width: isHeadingToPickup ? 4 : 5,
                zIndex: cargoSegmentBaseZ + s,
                jointType: JointType.round,
                startCap: Cap.roundCap,
                endCap: Cap.roundCap,
                consumeTapEvents: true,
                onTap: () => selectRouteOption(i),
              ),
            );
          }
        }
      } else {
        // Unselected Alternative Route Line (Subtle Secondary Slate Gray)
        newPolylines.add(
          Polyline(
            polylineId: PolylineId('real_route_$i'),
            points: route.points,
            color: const Color(0xFF64748B).withValues(alpha: 0.55),
            width: 4,
            zIndex: 2,
            jointType: JointType.round,
            consumeTapEvents: true,
            onTap: () => selectRouteOption(i),
          ),
        );
      }
    }

    polylines(newPolylines);
    updateMarkersWithBookings();

    if (updateCamera && !isNavigating.value) {
      final allCoords = [
        driverPos,
        ...driverToPickupPoints,
        ...activeRoute.points,
        pickup,
        dropoff,
      ];
      _fitMapCameraToBounds(allCoords);
    }
  }

  void _updateRoutePolylinesAndInfo(
    BookingModel booking,
    LatLng driverPos,
    LatLng pickup,
    LatLng dropoff,
    List<LatLng> driverToPickupPoints,
    List<LatLng> pickupToDropoffPoints, {
    LatLng? rawPickup,
    LatLng? rawDropoff,
    bool updateCamera = true,
  }) {
    double driverToPickupDist = _calculatePolylineDistance(driverToPickupPoints);
    double pickupToDropoffDist = _calculatePolylineDistance(pickupToDropoffPoints);

    double totalDistanceKm = (driverToPickupDist + pickupToDropoffDist) / 1000;
    if (totalDistanceKm <= 0) totalDistanceKm = booking.distance;

    routeDistance.value = '${totalDistanceKm.toStringAsFixed(1)} km';

    final int minutes = ((totalDistanceKm / 40) * 60).round().clamp(5, 1440);
    routeDuration.value = WebRoadRoutingHelper.formatDuration(minutes);

    final newPolylines = <Polyline>{};
    final normStatus = _normalizeTaskStatus(booking.status);
    final isHeadingToPickup = (normStatus == 'en_route_pickup' || normStatus == 'arrived_pickup');

    if (driverToPickupPoints.length >= 2) {
      final pickupCasingZ = isHeadingToPickup ? 25 : 3;
      final pickupLineZ = isHeadingToPickup ? 26 : 4;

      newPolylines.add(
        Polyline(
          polylineId: PolylineId('casing_driver_pickup_${booking.id}'),
          points: driverToPickupPoints,
          color: isHeadingToPickup ? const Color(0xFF0F172A) : const Color(0xFF0F172A).withValues(alpha: 0.6),
          width: isHeadingToPickup ? 8 : 6,
          zIndex: pickupCasingZ,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ),
      );
      newPolylines.add(
        Polyline(
          polylineId: PolylineId('driver_pickup_${booking.id}'),
          points: driverToPickupPoints,
          color: isHeadingToPickup ? const Color(0xFF2563EB) : const Color(0xFF38BDF8),
          width: isHeadingToPickup ? 5 : 4,
          zIndex: pickupLineZ,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ),
      );
    }

    // Off-road dashed gate / walking access lines for properties set back from the road (Uber-Style)
    if (rawPickup != null) {
      final double distToRawPickup = Geolocator.distanceBetween(
        pickup.latitude, pickup.longitude,
        rawPickup.latitude, rawPickup.longitude,
      );
      if (distToRawPickup > 12.0) {
        newPolylines.add(
          Polyline(
            polylineId: PolylineId('pickup_access_${booking.id}'),
            points: [pickup, rawPickup],
            color: const Color(0xFF10B981).withValues(alpha: 0.70),
            width: 3,
            patterns: [PatternItem.dash(10), PatternItem.gap(6)],
            startCap: Cap.roundCap,
            endCap: Cap.roundCap,
            zIndex: 10,
          ),
        );
      }
    }

    if (rawDropoff != null) {
      final double distToRawDropoff = Geolocator.distanceBetween(
        dropoff.latitude, dropoff.longitude,
        rawDropoff.latitude, rawDropoff.longitude,
      );
      if (distToRawDropoff > 12.0) {
        newPolylines.add(
          Polyline(
            polylineId: PolylineId('dropoff_access_${booking.id}'),
            points: [dropoff, rawDropoff],
            color: const Color(0xFFEF4444).withValues(alpha: 0.70),
            width: 3,
            patterns: [PatternItem.dash(10), PatternItem.gap(6)],
            startCap: Cap.roundCap,
            endCap: Cap.roundCap,
            zIndex: 10,
          ),
        );
      }
    }

    if (pickupToDropoffPoints.length >= 2) {
      final cargoCasingZ = isHeadingToPickup ? 5 : 25;
      final cargoLineZ = isHeadingToPickup ? 6 : 26;

      newPolylines.add(
        Polyline(
          polylineId: PolylineId('casing_primary_route_${booking.id}'),
          points: pickupToDropoffPoints,
          color: const Color(0xFF0F172A),
          width: isHeadingToPickup ? 6 : 8,
          zIndex: cargoCasingZ,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ),
      );
      newPolylines.add(
        Polyline(
          polylineId: PolylineId('primary_route_${booking.id}'),
          points: pickupToDropoffPoints,
          color: const Color(0xFF10B981), // Emerald Green Default
          width: isHeadingToPickup ? 4 : 5,
          zIndex: cargoLineZ,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ),
      );
    }

    polylines(newPolylines);
    updateMarkersWithBookings();

    if (updateCamera && !isNavigating.value) {
      _fitMapCameraToBounds([driverPos, ...driverToPickupPoints, ...pickupToDropoffPoints, pickup, dropoff]);
    }
  }

  double _calculatePolylineDistance(List<LatLng> points) {
    double dist = 0;
    for (int i = 0; i < points.length - 1; i++) {
      dist += Geolocator.distanceBetween(
        points[i].latitude,
        points[i].longitude,
        points[i + 1].latitude,
        points[i + 1].longitude,
      );
    }
    return dist;
  }

  void _fitMapCameraToBounds(List<LatLng> coordinates) {
    if (coordinates.isEmpty || mapController == null) return;

    double minLat = coordinates.first.latitude;
    double maxLat = coordinates.first.latitude;
    double minLng = coordinates.first.longitude;
    double maxLng = coordinates.first.longitude;

    for (var latLng in coordinates) {
      if (latLng.latitude < minLat) minLat = latLng.latitude;
      if (latLng.latitude > maxLat) maxLat = latLng.latitude;
      if (latLng.longitude < minLng) minLng = latLng.longitude;
      if (latLng.longitude > maxLng) maxLng = latLng.longitude;
    }

    final bounds = LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );

    _safeAnimateCamera(CameraUpdate.newLatLngBounds(bounds, 80));
  }

  /// Re-fit camera to current selected route
  void reframeSelectedRoute() {
    DriverPreferencesService.instance.triggerHaptic(selection: true);
    if (selectedBooking.value == null) return;
    final booking = selectedBooking.value!;
    final driverPos = currentPosition.value ?? const LatLng(5.6037, -0.1870);
    final pickup = booking.pickupLocation != null ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude) : driverPos;
    final dropoff = booking.dropoffLocation != null ? LatLng(booking.dropoffLocation!.latitude, booking.dropoffLocation!.longitude) : pickup;
    final stopPoints = booking.stops
        .where((s) => s['lat'] != null && s['lng'] != null)
        .map((s) => LatLng((s['lat'] as num).toDouble(), (s['lng'] as num).toDouble()))
        .toList();
    final activePoints = realRouteResults.isNotEmpty
        ? realRouteResults[selectedRouteOption.value.clamp(0, realRouteResults.length - 1)].points
        : const <LatLng>[];

    _fitMapCameraToBounds([driverPos, pickup, ...stopPoints, dropoff, ...activePoints]);
  }

  Timer? _autoRecenterTimer;

  void onUserMovedCamera() {
    if (!isNavigating.value) return;

    isCameraLockedToDriver.value = false;
    _autoRecenterTimer?.cancel();

    // Auto-recenter camera back onto driver 3D cockpit view after 5 seconds of inactivity
    _autoRecenterTimer = Timer(const Duration(seconds: 5), () {
      if (isNavigating.value) {
        recenterCameraOnDriver();
      }
    });
  }

  /// Recenter Map Camera onto Driver Truck Position
  void recenterCameraOnDriver() {
    _autoRecenterTimer?.cancel();
    isCameraLockedToDriver.value = true;
    if (currentPosition.value != null && mapController != null) {
      if (isNavigating.value) {
        _safeAnimateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(
              target: currentPosition.value!,
              zoom: 18.2,
              tilt: 60.0,
              bearing: currentBearing.value,
            ),
          ),
        );
      } else {
        _safeAnimateCamera(CameraUpdate.newLatLngZoom(currentPosition.value!, 15.5));
      }
    }
  }

  double _smoothBearing(double oldBearing, double newBearing) {
    double diff = newBearing - oldBearing;
    while (diff < -180) diff += 360;
    while (diff > 180) diff -= 360;
    return oldBearing + (diff * 0.35);
  }

  /// Start Real-Time Location Stream & Dynamic Route Redrawing
  void startLocationUpdates() {
    // Corporate Fleet Owners view their live fleet trucks rather than broadcasting office GPS
    if (isBusinessAccount) {
      stopLocationUpdates();
      return;
    }
    final bool highAccuracy = DriverPreferencesService.instance.highAccuracyGps.value;
    late final LocationSettings locationSettings;

    if (defaultTargetPlatform == TargetPlatform.android) {
      locationSettings = AndroidSettings(
        accuracy: highAccuracy ? LocationAccuracy.bestForNavigation : LocationAccuracy.high,
        distanceFilter: highAccuracy ? 5 : 15,
        forceLocationManager: false,
        intervalDuration: Duration(milliseconds: highAccuracy ? 1000 : 3000),
      );
    } else if (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS) {
      locationSettings = AppleSettings(
        accuracy: highAccuracy ? LocationAccuracy.bestForNavigation : LocationAccuracy.high,
        distanceFilter: highAccuracy ? 5 : 15,
        activityType: ActivityType.automotiveNavigation,
      );
    } else {
      locationSettings = LocationSettings(
        accuracy: highAccuracy ? LocationAccuracy.high : LocationAccuracy.medium,
        distanceFilter: highAccuracy ? 5 : 15,
      );
    }

    positionStream?.cancel();
    positionStream = Geolocator.getPositionStream(locationSettings: locationSettings).listen((Position position) async {
      // Anti-fraud: ignore spoofed/mocked GPS coordinates on mobile devices
      if (!kIsWeb && position.isMocked) {
        debugPrint('[DASHBOARD GPS] Ignored mocked GPS reading');
        return;
      }

      final oldPos = currentPosition.value;
      final newPos = LatLng(position.latitude, position.longitude);

      final double distMoved = oldPos != null
          ? Geolocator.distanceBetween(oldPos.latitude, oldPos.longitude, newPos.latitude, newPos.longitude)
          : 0.0;

      // Stationary noise filter: Freeze position and bearing when vehicle is stopped or jittering (< 3.0m or speed < 1.0 m/s)
      if (oldPos != null && (distMoved < 3.0 || position.speed < 0.8)) {
        return;
      }

      currentPosition.value = newPos;
      currentSpeedKmh.value = (position.speed * 3.6).clamp(0, 180);

      // Only update orientation bearing when actually moving with significant displacement (dist >= 3.5m and speed >= 1.0 m/s)
      if (distMoved >= 3.5 && position.speed >= 1.0) {
        double rawBearing = currentBearing.value;
        if (position.heading > 0 && position.headingAccuracy > 0 && position.headingAccuracy < 35) {
          rawBearing = position.heading;
        } else if (oldPos != null) {
          rawBearing = Geolocator.bearingBetween(oldPos.latitude, oldPos.longitude, newPos.latitude, newPos.longitude);
        }
        currentBearing.value = _smoothBearing(currentBearing.value, rawBearing);
      }

      // Throttle Firestore location updates (once every 4 seconds or >8m moved)
      final now = DateTime.now();
      final isCompanyDriver = GetStorage().read('is_company_driver') == true;
      final driver = currentDriver.value;
      // Never broadcast GPS until profile is loaded for non-company accounts (prevents cold-start Business Owner GPS leak)
      final canBroadcastTelemetry = isCompanyDriver || (driver != null && !driver.isBusiness);
      if (canBroadcastTelemetry &&
          (now.difference(_lastFirestoreUpdateTime).inMilliseconds > 4000 || distMoved > 8.0)) {
        _lastFirestoreUpdateTime = now;
        final authRepo = Get.find<AuthenticationRepository>();
        final activeBooking = activeTasks.isNotEmpty ? activeTasks.first : null;
        authRepo.updateDriverLocation(
          GeoPoint(position.latitude, position.longitude),
          heading: currentBearing.value,
          speedKmh: currentSpeedKmh.value,
          activeBookingId: activeBooking?.id,
          assignedTruckId: activeBooking?.assignedTruckId,
          licensePlate: activeBooking?.vehiclePlate ?? driver?.licensePlate,
          truckType: activeBooking?.truckType.isNotEmpty == true ? activeBooking!.truckType : driver?.vehicleType,
          truckName: driver?.vehicleModel,
          driverName: driver?.fullName,
          isBusinessOwner: isBusinessAccount,
        );
      }

      // Smoothly animate 3D truck marker along asphalt
      updateDriverMarkerSmoothly(newPos, currentBearing.value);

      // Throttle 3D Camera Follow animation (once every 1.5s or >5m moved while actively navigating)
      if (isNavigating.value && isCameraLockedToDriver.value && mapController != null) {
        if (now.difference(_lastCameraAnimTime).inMilliseconds > 1500 && distMoved >= 4.0) {
          _lastCameraAnimTime = now;
          _safeAnimateCamera(
            CameraUpdate.newCameraPosition(
              CameraPosition(
                target: newPos,
                zoom: currentZoomLevel.value,
                tilt: 58.0,
                bearing: currentBearing.value,
              ),
            ),
          );
        }
      }

      if (selectedBooking.value != null && !isFetchingRoute.value) {
        final booking = selectedBooking.value!;
        final pickup = (booking.pickupLocation != null && booking.pickupLocation!.latitude != 0)
            ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
            : newPos;
        final dropoff = (booking.dropoffLocation != null && booking.dropoffLocation!.latitude != 0)
            ? LatLng(booking.dropoffLocation!.latitude, booking.dropoffLocation!.longitude)
            : LatLng(pickup.latitude + 0.015, pickup.longitude + 0.015);

        if (isNavigating.value) {
          _updateInAppNavigationStep(booking, oldPos, newPos);
        }

        // Throttle Polyline Rebuilds: ONLY rebuild when moved >= 20 meters along the route
        final distFromLastPolyline = _lastPolylineUpdatePos != null
            ? Geolocator.distanceBetween(_lastPolylineUpdatePos!.latitude, _lastPolylineUpdatePos!.longitude, newPos.latitude, newPos.longitude)
            : 100.0;

        if (distFromLastPolyline >= 20.0 && realRouteResults.isNotEmpty) {
          _lastPolylineUpdatePos = newPos;
          final selIdx = selectedRouteOption.value.clamp(0, realRouteResults.length - 1);
          final rPoints = realRouteResults[selIdx].points;
          final LatLng snappedPickup = rPoints.isNotEmpty ? rPoints.first : pickup;
          final LatLng snappedDropoff = rPoints.isNotEmpty ? rPoints.last : dropoff;

          final smartApproach = _getSmartApproachPoints(booking, newPos, snappedPickup);
          _updateMultiRoutePolylinesAndInfo(
            booking: booking,
            driverPos: newPos,
            pickup: snappedPickup,
            dropoff: snappedDropoff,
            rawPickup: pickup,
            rawDropoff: dropoff,
            driverToPickupPoints: smartApproach,
            realRoutes: realRouteResults,
            updateCamera: false,
          );
        }

        // Check perpendicular off-route distance to current approach route ONLY while actively navigating and moved
        if (isNavigating.value && distMoved >= 5.0) {
          final cachedApproach = _lastApproachRoutePointsByBookingId[booking.id] ?? _lastApproachRoutePoints;
          if (cachedApproach.length >= 2) {
            final double distToPickup = Geolocator.distanceBetween(
              newPos.latitude,
              newPos.longitude,
              pickup.latitude,
              pickup.longitude,
            );
            double perpDist = _getPerpendicularDistanceToRoute(newPos, cachedApproach);

            final now = DateTime.now();
            final hasReroutedRecently = _lastRerouteTime != null && now.difference(_lastRerouteTime!).inSeconds < 40;

            // If driver is > 45m off-route and not already inside the pickup depot/compound (<= 140m), reroute
            if (perpDist > 45 && !_isRerouting && !hasReroutedRecently && distToPickup > 140) {
              _isRerouting = true;
              _lastRerouteTime = now;
              try {
                final selIdx = selectedRouteOption.value.clamp(0, realRouteResults.length - 1);
                final rPoints = realRouteResults[selIdx].points;
                final LatLng snappedPickup = rPoints.isNotEmpty ? rPoints.first : pickup;
                final LatLng snappedDropoff = rPoints.isNotEmpty ? rPoints.last : dropoff;

                final approachDirections = await fetchRealGoogleDirectionsWithTraffic(
                  origin: newPos,
                  destination: snappedPickup,
                  includeAlternatives: false,
                );
                if (approachDirections.isNotEmpty) {
                  final freshRoad = approachDirections.first.points;
                  if (freshRoad.isNotEmpty) {
                    freshRoad[freshRoad.length - 1] = snappedPickup;
                  }
                  _lastApproachRoutePointsByBookingId[booking.id] = freshRoad;
                  _lastApproachNavStepsByBookingId[booking.id] = approachDirections.first.navSteps;
                  activeNavStepIndex.value = 0;
                  _lastAnnouncedStepIndex = -1;

                  _lastPolylineUpdatePos = newPos;
                  _updateMultiRoutePolylinesAndInfo(
                    booking: booking,
                    driverPos: newPos,
                    pickup: snappedPickup,
                    dropoff: snappedDropoff,
                    rawPickup: pickup,
                    rawDropoff: dropoff,
                    driverToPickupPoints: freshRoad,
                    realRoutes: realRouteResults,
                    updateCamera: false,
                  );
                }
              } catch (_) {
              } finally {
                _isRerouting = false;
              }
            }
          }
        }
      }
    }, onError: (Object error) {
      if (kDebugMode) {
        debugPrint('[LOCATION STREAM] Ignored geolocation stream error: $error');
      }
    });
  }

  void _updateInAppNavigationStep(BookingModel booking, LatLng? oldPos, LatLng newPos) async {
    final pickup = (booking.pickupLocation != null && booking.pickupLocation!.latitude != 0)
        ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
        : newPos;

    // Speed-based dynamic 3D camera zoom & tilt
    if (isNavigating.value && isCameraLockedToDriver.value && mapController != null) {
      double speedKmh = currentSpeedKmh.value;
      double dynamicZoom = speedKmh > 50 ? 16.8 : (speedKmh < 15 ? 18.2 : 17.5);

      _safeAnimateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: newPos,
            zoom: dynamicZoom,
            tilt: 60.0,
            bearing: currentBearing.value,
          ),
        ),
      );
    }

    double distToPickup = Geolocator.distanceBetween(newPos.latitude, newPos.longitude, pickup.latitude, pickup.longitude);

    // PHASE 1: EN ROUTE TO PICKUP
    if (distToPickup > 50) {
      final approachSteps = _lastApproachNavStepsByBookingId[booking.id] ?? [];

      if (approachSteps.isNotEmpty) {
        int index = activeNavStepIndex.value.clamp(0, approachSteps.length - 1);
        final currentStep = approachSteps[index];

        double distToEndOfStep = Geolocator.distanceBetween(
          newPos.latitude, newPos.longitude,
          currentStep.endLocation.latitude, currentStep.endLocation.longitude,
        );

        if (distToEndOfStep < 35 && index < approachSteps.length - 1) {
          index++;
          activeNavStepIndex.value = index;
        }

        final activeStep = approachSteps[index];
        double remainingStepDist = Geolocator.distanceBetween(
          newPos.latitude, newPos.longitude,
          activeStep.endLocation.latitude, activeStep.endLocation.longitude,
        );

        currentInstruction.value = activeStep.instruction;
        nextManeuverIcon.value = activeStep.icon;

        if (remainingStepDist >= 1000) {
          nextManeuverDistance.value = 'In ${(remainingStepDist / 1000).toStringAsFixed(1)} km';
        } else {
          nextManeuverDistance.value = 'In ${remainingStepDist.round()} m';
        }

        if (index + 1 < approachSteps.length) {
          nextUpcomingInstruction.value = 'Then ${approachSteps[index + 1].instruction}';
        } else {
          nextUpcomingInstruction.value = 'Arriving at Pickup: ${booking.pickupAddress}';
        }

        if (_lastAnnouncedStepIndex != index) {
          _lastAnnouncedStepIndex = index;
          speakInstruction(activeStep.instruction);
        } else if (remainingStepDist <= 120 && remainingStepDist > 80 && currentSpeedKmh.value >= 10) {
          speakInstruction('In 100 meters, ${activeStep.instruction}');
        }

        return;
      }
    }

    // PHASE 2: EN ROUTE TO DROPOFF (FREIGHT TRIP)
    if (realRouteResults.isNotEmpty) {
      final activeRoute = realRouteResults[selectedRouteOption.value.clamp(0, realRouteResults.length - 1)];
      final steps = activeRoute.navSteps;

      if (steps.isNotEmpty) {
        int index = activeNavStepIndex.value.clamp(0, steps.length - 1);
        final currentStep = steps[index];

        double distToEndOfStep = Geolocator.distanceBetween(
          newPos.latitude, newPos.longitude,
          currentStep.endLocation.latitude, currentStep.endLocation.longitude,
        );

        if (distToEndOfStep < 35 && index < steps.length - 1) {
          index++;
          activeNavStepIndex.value = index;
        }

        final activeStep = steps[index];
        double remainingStepDist = Geolocator.distanceBetween(
          newPos.latitude, newPos.longitude,
          activeStep.endLocation.latitude, activeStep.endLocation.longitude,
        );

        currentInstruction.value = activeStep.instruction;
        nextManeuverIcon.value = activeStep.icon;

        if (remainingStepDist >= 1000) {
          nextManeuverDistance.value = 'In ${(remainingStepDist / 1000).toStringAsFixed(1)} km';
        } else {
          nextManeuverDistance.value = 'In ${remainingStepDist.round()} m';
        }

        if (index + 1 < steps.length) {
          nextUpcomingInstruction.value = 'Then ${steps[index + 1].instruction}';
        } else {
          nextUpcomingInstruction.value = 'Arriving at destination ahead';
        }

        if (_lastAnnouncedStepIndex != index) {
          _lastAnnouncedStepIndex = index;
          speakInstruction('${nextManeuverDistance.value}, ${activeStep.instruction}');
        } else if (remainingStepDist <= 100 && remainingStepDist > 70) {
          speakInstruction('In 100 meters, ${activeStep.instruction}');
        }

        return;
      }
    }

    // Fallback
    if (distToPickup > 50) {
      nextManeuverIcon.value = Iconsax.location;
      if (distToPickup >= 1000) {
        nextManeuverDistance.value = 'In ${(distToPickup / 1000).toStringAsFixed(1)} km';
      } else {
        nextManeuverDistance.value = 'In ${distToPickup.round()} m';
      }
      currentInstruction.value = 'Head to Pickup: ${booking.pickupAddress}';
      nextUpcomingInstruction.value = 'Deliver to: ${booking.dropoffAddress}';
    } else {
      nextManeuverIcon.value = Iconsax.location_tick;
      nextManeuverDistance.value = 'Arriving';
      currentInstruction.value = 'Arriving at Pickup Location';
      nextUpcomingInstruction.value = 'Next: Load freight cargo';
    }
  }

  void stopLocationUpdates() {
    positionStream?.cancel();
  }

  double _interpolateAngle(double start, double end, double t) {
    double diff = end - start;
    while (diff < -180) diff += 360;
    while (diff > 180) diff -= 360;
    return start + (diff * t);
  }

  void updateDriverMarkerSmoothly(LatLng targetPos, double targetBearing) {
    if (isBusinessAccount || customDriverMarkerIcon == null) return;

    final startPos = currentPosition.value ?? targetPos;
    final startBearing = currentBearing.value;

    if (startPos.latitude == targetPos.latitude && startPos.longitude == targetPos.longitude) {
      return;
    }

    _dashboardAnimTimer?.cancel();

    const totalSteps = 12; // 12 steps @ 25ms = 300ms 60 FPS smooth gliding interpolation
    int currentStep = 0;

    _dashboardAnimTimer = Timer.periodic(const Duration(milliseconds: 25), (timer) {
      currentStep++;
      final double t = (currentStep / totalSteps).clamp(0.0, 1.0);

      final double lat = startPos.latitude + (targetPos.latitude - startPos.latitude) * t;
      final double lng = startPos.longitude + (targetPos.longitude - startPos.longitude) * t;
      final LatLng interpolatedPos = LatLng(lat, lng);

      final double interpolatedBearing = _interpolateAngle(startBearing, targetBearing, t);

      currentPosition.value = interpolatedPos;
      currentBearing.value = interpolatedBearing;

      final updatedDriverMarker = Marker(
        markerId: const MarkerId('driver'),
        position: interpolatedPos,
        rotation: interpolatedBearing,
        flat: true,
        anchor: const Offset(0.5, 0.5),
        infoWindow: const InfoWindow(title: 'You are here'),
        icon: customDriverMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      );

      final List<Marker> current = markers
          .where((m) => m.markerId.value != 'driver' && m.markerId.value != 'driver_active_marker')
          .toList();
      current.add(updatedDriverMarker);
      markers.assignAll(current);

      if (currentStep >= totalSteps) {
        timer.cancel();
      }
    });
  }

  void updateDriverMarker(Position position) {
    updateMarkersWithBookings();
  }

  /// Deselect job and clear map polylines
  void clearSelection() {
    // DO NOT clear selection if driver is handling an active task!
    if (activeTasks.isNotEmpty) {
      DriverPreferencesService.instance.triggerHaptic(selection: true);
      if (polylines.isEmpty) {
        _drawActiveTaskRouteOnMap(activeTasks.first);
      }
      return;
    }

    // Ignore accidental map taps while fetching route or right after job selection
    if (isFetchingRoute.value) return;
    if (_lastSelectionTime != null && DateTime.now().difference(_lastSelectionTime!).inMilliseconds < 1200) {
      return;
    }

    DriverPreferencesService.instance.triggerHaptic(selection: true);
    selectedBooking.value = null;
    polylines.clear();
    realRouteResults.clear();
    routeDistance.value = '';
    routeDuration.value = '';
    isNavigating.value = false;
    try {
      flutterTts.stop();
    } catch (_) {}
    updateMarkersWithBookings();
    if (currentPosition.value != null && mapController != null) {
      _safeAnimateCamera(CameraUpdate.newLatLng(currentPosition.value!));
    }
  }

  /// Safely animates the dashboard map camera and auto-clears stale disposed controllers.
  Future<void> _safeAnimateCamera(CameraUpdate update) async {
    final ctrl = mapController;
    if (ctrl == null) return;
    try {
      await ctrl.animateCamera(update);
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (e is StateError || msg.contains('disposed') || msg.contains('bad state')) {
        if (identical(mapController, ctrl)) {
          mapController = null;
        }
      }
    }
  }

  void onMapDisposed(GoogleMapController? controller) {
    if (controller == null || identical(mapController, controller)) {
      mapController = null;
    }
  }

  void onMapCreated(GoogleMapController controller) async {
    mapController = controller;
    if (customDriverMarkerIcon == null) {
      await loadCustomMarkerIcons();
    }
    updateMarkersWithBookings();
    if (currentPosition.value != null) {
      _safeAnimateCamera(CameraUpdate.newLatLng(currentPosition.value!));
    }
  }
}
