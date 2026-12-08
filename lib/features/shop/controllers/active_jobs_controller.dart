import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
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
import '../../../data/repositories/authentication/authentication_repository.dart';
import '../../../data/repositories/bookings/booking_repository.dart';
import '../../../data/services/driver_preferences_service.dart';
import '../../../data/services/geofence_config_service.dart';
import '../../../data/services/routing/web_road_routing_helper.dart';
import '../../../utils/constants/api_constants.dart';
import '../../../utils/constants/colors.dart';
import '../../../utils/formatters/formatter.dart';
import '../../../commons/widgets/loader/loaders.dart';
import '../models/booking_model.dart';
import '../screens/chat/trip_chat_screen.dart';
import 'driver/driver_dashboard_controller.dart';
import 'driver_earnings_controller.dart';

class ActiveJobsController extends GetxController {
  static ActiveJobsController get instance => Get.find();

  final RxList<BookingModel> activeBookings = <BookingModel>[].obs;
  final RxList<BookingModel> completedBookings = <BookingModel>[].obs;
  final RxList<BookingModel> cancelledBookings = <BookingModel>[].obs;
  final RxList<BookingModel> allBookings = <BookingModel>[].obs;
  final RxBool isLoading = true.obs;

  // Active Job Navigation Map Observables
  final Rx<LatLng?> driverLocation = Rx<LatLng?>(null);
  final RxSet<Marker> detailMarkers = <Marker>{}.obs;
  final RxSet<Polyline> detailPolylines = <Polyline>{}.obs;
  final RxString detailDistance = ''.obs;
  final RxString detailDuration = ''.obs;
  final RxBool isLoadingDetailRoute = false.obs;

  // Real Google Maps Traffic & Alternative Route Observables
  final RxString trafficCondition = 'Smooth Traffic Flow'.obs;
  final RxInt selectedRouteOption = 0.obs;
  final RxList<RealRouteResult> realRouteResults = <RealRouteResult>[].obs;
  final RxBool isTrafficEnabled = false.obs;

  // In-App 3D Voice Navigation Observables
  final RxBool isNavigating = false.obs;
  final RxBool isMuted = false.obs;
  final RxString currentInstruction = ''.obs;
  final RxString nextManeuverDistance = ''.obs;
  final Rx<IconData> nextManeuverIcon = Rx<IconData>(Iconsax.location);
  final FlutterTts flutterTts = FlutterTts();
  String _lastSpokenInstruction = '';

  BitmapDescriptor? customPickupMarkerIcon;
  BitmapDescriptor? customDropoffMarkerIcon;
  BitmapDescriptor? customDriverMarkerIcon;
  final RxDouble driverBearing = 0.0.obs;
  final RxDouble currentZoomLevel = 13.0.obs;
  final RxBool isCameraLockedToDriver = true.obs;
  LatLng? _lastPolylineUpdatePos;
  List<LatLng> _lastApproachRoutePoints = [];
  final Map<String, List<LatLng>> _lastApproachRoutePointsByBookingId = {};
  bool _isLoadingRoute = false;
  bool _isRerouting = false;
  DateTime? _lastRerouteTime;
  Timer? _activeJobAnimTimer;
  final Map<String, BitmapDescriptor> _topDownTruckCache = {};

  StreamSubscription? _activeSubscription;
  StreamSubscription? _cancelledSubscription;
  StreamSubscription<Position>? _positionSubscription;
  StreamSubscription<DatabaseEvent>? _remoteTruckRtdbSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _remoteBookingLocSub;
  StreamSubscription<User?>? _authSubscription;
  BookingModel? _currentTrackingBooking;
  GoogleMapController? detailMapController;
  final Map<String, List<LatLng>> _routeCache = {};

  // Canonical raw sources merged strictly by _rebuildCategorizedBookings()
  List<BookingModel> _driverBookingsRaw = [];
  List<BookingModel> _cancelledHistoryRaw = [];
  String? _subscribedScopeKey;

  static const String _activeJobsCacheKey = 'cached_active_jobs_v1';
  final GetStorage _storage = GetStorage();

  @override
  void onInit() {
    super.onInit();
    isMuted.value = !DriverPreferencesService.instance.voiceGuidance.value;
    isTrafficEnabled.value = DriverPreferencesService.instance.trafficOverlay.value;
    _initTts();
    loadCustomMarkerIcons();

    // Load cached active jobs immediately for instant cold start display
    _loadCachedActiveJobs();

    // Listen to Firebase Auth state changes for instant cold-start active task loading
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user == null) {
        resetOnLogout();
      } else {
        fetchActiveJobs();
      }
    });

    fetchActiveJobs();
  }

  void _loadCachedActiveJobs() {
    try {
      final cachedData = _storage.read<List<dynamic>>(_activeJobsCacheKey);
      if (cachedData != null && cachedData.isNotEmpty) {
        final currentDriverId = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid;
        final cachedBookings = cachedData
            .map((item) => BookingModel.fromMap(Map<String, dynamic>.from(item as Map)))
            .where((b) {
              if (!b.isActiveStatus) return false;
              final belongsToCurrentDriver =
                  currentDriverId == null ||
                  currentDriverId.isEmpty ||
                  b.driverId == currentDriverId ||
                  b.assignedDriverId == currentDriverId ||
                  b.companyId == currentDriverId;
              return belongsToCurrentDriver;
            })
            .toList();

        if (cachedBookings.isNotEmpty) {
          _driverBookingsRaw = List<BookingModel>.from(cachedBookings);
          _rebuildCategorizedBookings(persistCache: false);
          isLoading.value = false;
        } else {
          // Purge any stale non-active entries from cache
          _storage.remove(_activeJobsCacheKey);
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error loading cached active jobs: $e');
      }
    }
  }

  void _saveCachedActiveJobs(List<BookingModel> bookings) {
    try {
      final strictlyActive = bookings.where((b) => b.isActiveStatus).toList();
      if (strictlyActive.isEmpty) {
        _storage.remove(_activeJobsCacheKey);
        return;
      }
      final jsonList = strictlyActive.map((b) => b.toJson()).toList();
      _storage.write(_activeJobsCacheKey, jsonList);
    } catch (e) {
      if (kDebugMode) {
        print('Error saving cached active jobs: $e');
      }
    }
  }

  /// Operational priority so the most urgent in-progress trip stays at the top of Active.
  int _activeStagePriority(BookingModel b) {
    final s = b.normalizedStatus;
    if (s == 'intransit' || s == 'pickedup' || s == 'loaded' || s == 'inprogress' || s == 'started' || s == 'arriveddropoff' || s == 'unloading') {
      return 0;
    }
    if (s == 'onthewaytopickup' || s == 'enroute' || s == 'enroutepickup' || s == 'arrivedpickup' || s == 'arrivedatpickup' || s == 'arrived' || s == 'loading') {
      return 1;
    }
    return 2; // confirmed / accepted / assigned / dispatched
  }

  /// Single deterministic source of truth that partitions all bookings into
  /// strictly mutually-exclusive Active, Completed, and Cancelled buckets.
  void _rebuildCategorizedBookings({bool persistCache = true}) {
    final Map<String, BookingModel> completedById = {};
    final Map<String, BookingModel> cancelledById = {};
    final Map<String, BookingModel> activeById = {};

    // 1. Collect all historical cancelled/released records from drivers/{uid}/cancelled_trips
    for (final b in _cancelledHistoryRaw) {
      if (b.id.isEmpty) continue;
      if (!b.isCancelledStatus) {
        b.status = 'cancelled';
      }
      cancelledById[b.id] = b;
    }

    // 2. Partition live bookings from the top-level `bookings` collection strictly
    for (final b in _driverBookingsRaw) {
      if (b.id.isEmpty) continue;

      if (b.isCancelledStatus) {
        // Catches shipper-cancelled & admin-cancelled bookings too (never leaks into Active)
        cancelledById[b.id] = b;
      } else if (b.isCompletedStatus) {
        completedById[b.id] = b;
      } else if (b.isActiveStatus) {
        activeById[b.id] = b;
      }
      // Open/pending/unassigned or unrecognized statuses are intentionally excluded from Active.
    }

    // 3. Hard mutual-exclusion invariant: no direct document ID in Completed or Cancelled
    //    can ever appear inside Active.
    for (final id in completedById.keys) {
      activeById.remove(id);
    }
    for (final entry in cancelledById.entries) {
      if (!entry.value.isCancelledRecord) {
        activeById.remove(entry.key);
      }
    }

    final nextActive = activeById.values.toList()
      ..sort((a, b) {
        final stageCmp = _activeStagePriority(a).compareTo(_activeStagePriority(b));
        if (stageCmp != 0) return stageCmp;
        return b.timestamp.compareTo(a.timestamp);
      });

    final nextCompleted = completedById.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    final nextCancelled = cancelledById.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    allBookings.value = List<BookingModel>.from(_driverBookingsRaw);
    activeBookings.value = nextActive;
    completedBookings.value = nextCompleted;
    cancelledBookings.value = nextCancelled;

    if (persistCache) {
      _saveCachedActiveJobs(nextActive);
    }
  }

  /// Ensures real-time listeners are active without tearing down existing subscriptions on rebuilds.
  void ensureSubscribed() {
    fetchActiveJobs(forceRefresh: false);
  }

  /// Cancels all Firestore/RTDB/GPS streams and clears user-scoped state cleanly before sign-out.
  void resetOnLogout() {
    _activeSubscription?.cancel();
    _activeSubscription = null;
    _cancelledSubscription?.cancel();
    _cancelledSubscription = null;
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _remoteTruckRtdbSub?.cancel();
    _remoteTruckRtdbSub = null;
    _remoteBookingLocSub?.cancel();
    _remoteBookingLocSub = null;
    _activeJobAnimTimer?.cancel();
    _activeJobAnimTimer = null;
    _subscribedScopeKey = null;
    _currentTrackingBooking = null;
    _driverBookingsRaw = [];
    _cancelledHistoryRaw = [];
    activeBookings.clear();
    completedBookings.clear();
    cancelledBookings.clear();
    allBookings.clear();
    isNavigating.value = false;
    isLoading.value = false;
    try {
      flutterTts.stop();
    } catch (_) {}
  }

  @override
  void onClose() {
    resetOnLogout();
    _authSubscription?.cancel();
    super.onClose();
  }

  void _initTts() async {
    try {
      await flutterTts.setLanguage('en-US');
      await flutterTts.setSpeechRate(0.48);
      await flutterTts.setVolume(1.0);
      await flutterTts.setPitch(1.0);
    } catch (e) {
      if (kDebugMode) {
        print('TTS Init Note: Active Job ($e)');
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

  void toggleTraffic() {
    DriverPreferencesService.instance.triggerHaptic(selection: true);
    isTrafficEnabled.value = !isTrafficEnabled.value;
    if (isTrafficEnabled.value) {
      Get.snackbar('Traffic Overlay Active', 'Live traffic congestion lines are now visible on the map.',
          snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.green, colorText: Colors.white);
    }
  }

  Future<void> loadCustomMarkerIcons() async {
    try {
      customDriverMarkerIcon = await _buildDriverLocationMarker();
    } catch (e) {
      if (kDebugMode) print('Error loading driver truck marker in active_jobs: $e');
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

    if (activeBookings.isNotEmpty) {
      loadActiveJobRoute(activeBookings.first);
    }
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

    // 8. Floating Top Micro-Pill Tag ("PICKUP" / "DROPOFF" / "STOP")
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
      mainColor: const Color(0xFF10B981),
      secondaryColor: const Color(0xFF047857),
      accentColor: const Color(0xFF34D399),
      badgeText: 'PICKUP',
      letter: 'A',
    );
  }

  /// Builds high-definition custom Crimson Red Dropoff Point pin (Destination 'B')
  Future<BitmapDescriptor> buildDropoffMarkerIcon() async {
    return _buildCustomPinMarker(
      mainColor: const Color(0xFFEF4444),
      secondaryColor: const Color(0xFFB91C1C),
      accentColor: const Color(0xFFF87171),
      badgeText: 'DROPOFF',
      letter: 'B',
    );
  }

  /// Builds numbered Amber Gold Intermediate Stop pin (Stop '1', '2', etc.)
  Future<BitmapDescriptor> buildStopMarkerIcon(int index) async {
    return _buildCustomPinMarker(
      mainColor: const Color(0xFFF59E0B),
      secondaryColor: const Color(0xFFB45309),
      accentColor: const Color(0xFFFBBF24),
      badgeText: 'STOP $index',
      letter: '$index',
    );
  }

  Future<BitmapDescriptor> getCachedTopDownTruckMarker({
    Color containerColor = const Color(0xFF0F172A),
    Color cabColor = const Color(0xFF10B981),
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
      cabColor: const Color(0xFF10B981),
      label: label,
    );
  }

  Future<BitmapDescriptor> buildTopDownTruckMarker({
    Color containerColor = const Color(0xFF0F172A),
    Color cabColor = const Color(0xFF10B981),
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

  bool _isBusinessObserverForBooking(BookingModel booking) {
    final storage = GetStorage();
    final isCompanyDriver = storage.read('is_company_driver') == true;
    if (isCompanyDriver) return false;
    if (Get.isRegistered<DriverDashboardController>() &&
        DriverDashboardController.instance.isBusinessAccount) {
      return true;
    }
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isNotEmpty &&
        storage.read('cached_account_uid') == uid &&
        (storage.read('cached_account_type') ?? '').toString().toLowerCase() == 'business') {
      return true;
    }
    final companyId = (booking.companyId ?? '').trim();
    final assignedDriverId = (booking.assignedDriverId ?? '').trim();
    if (uid.isNotEmpty &&
        companyId == uid &&
        assignedDriverId.isNotEmpty &&
        assignedDriverId != uid) {
      return true;
    }
    return false;
  }

  /// Public check: true when the signed-in user is the Fleet Manager (Company Account)
  /// viewing a dispatched company trip rather than the driver executing it in the cab.
  bool isBusinessManagerForBooking(BookingModel booking) =>
      _isBusinessObserverForBooking(booking);

  void initActiveJobMap(BookingModel booking) {
    // Clear any stale polylines/routes from a previously viewed trip
    detailPolylines.clear();
    realRouteResults.clear();
    selectedRouteOption.value = 0;
    _lastApproachRoutePoints = [];
    _isLoadingRoute = false;
    _isRerouting = false;
    _lastRerouteTime = null;

    if (_isBusinessObserverForBooking(booking)) {
      driverLocation.value = null;
      // Seed immediately from live fleet telemetry if available
      if (Get.isRegistered<DriverDashboardController>()) {
        final liveMap = DriverDashboardController.instance.liveFleetTrucks;
        final truckKey = (booking.assignedTruckId ?? '').trim();
        final assignedDrvId = (booking.assignedDriverId ?? '').trim();
        Map<String, dynamic>? liveEntry = truckKey.isNotEmpty ? liveMap[truckKey] : null;
        if (liveEntry == null && assignedDrvId.isNotEmpty) {
          for (final v in liveMap.values) {
            if ((v['driverId'] ?? '').toString() == assignedDrvId) {
              liveEntry = v;
              break;
            }
          }
        }
        if (liveEntry != null) {
          final lat = (liveEntry['lat'] as num?)?.toDouble();
          final lng = (liveEntry['lng'] as num?)?.toDouble();
          if (lat != null && lng != null && lat != 0 && lng != 0) {
            driverLocation.value = LatLng(lat, lng);
            driverBearing.value = (liveEntry['heading'] as num?)?.toDouble() ??
                (liveEntry['bearing'] as num?)?.toDouble() ??
                0.0;
          }
        }
      }
      _startRemoteFleetTruckTracking(booking);
      loadActiveJobRoute(booking);
      return;
    }

    if (driverLocation.value == null && Get.isRegistered<DriverDashboardController>()) {
      final dashPos = Get.find<DriverDashboardController>().currentPosition.value;
      if (dashPos != null) {
        driverLocation.value = dashPos;
      }
    }

    _startDriverLocationUpdates(booking);
    loadActiveJobRoute(booking);
  }

  /// Passively tracks the assigned fleet truck for Business Owners (never overwrites truck GPS)
  void _startRemoteFleetTruckTracking(BookingModel booking) {
    _currentTrackingBooking = booking;
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _remoteTruckRtdbSub?.cancel();
    _remoteBookingLocSub?.cancel();

    final companyId = (booking.companyId ?? '').trim().isNotEmpty
        ? booking.companyId!.trim()
        : (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    final truckId = (booking.assignedTruckId ?? '').trim();
    final assignedDriverId = (booking.assignedDriverId ?? '').trim();

    String? rtdbPath;
    if (companyId.isNotEmpty && truckId.isNotEmpty) {
      rtdbPath = 'fleet_live/$companyId/$truckId';
    } else if (assignedDriverId.isNotEmpty) {
      rtdbPath = 'drivers_live/fleet_$assignedDriverId';
    }

    if (rtdbPath != null) {
      try {
        _remoteTruckRtdbSub = FirebaseDatabase.instance.ref(rtdbPath).onValue.listen((event) {
          final raw = event.snapshot.value;
          if (raw is Map) {
            final lat = (raw['lat'] as num?)?.toDouble();
            final lng = (raw['lng'] as num?)?.toDouble();
            if (lat != null && lng != null && lat != 0 && lng != 0) {
              final newPos = LatLng(lat, lng);
              final bearing = (raw['heading'] as num?)?.toDouble() ??
                  (raw['bearing'] as num?)?.toDouble() ??
                  driverBearing.value;
              _updateDriverMarkerOnActiveMapSmoothly(newPos, bearing);
            }
          }
        });
      } catch (_) {}
    }

    // Fallback listener on booking.driverLocation written by the assigned company driver
    if (booking.id.trim().isNotEmpty) {
      _remoteBookingLocSub = FirebaseFirestore.instance
          .collection('bookings')
          .doc(booking.id)
          .snapshots()
          .listen((snap) {
        final data = snap.data();
        if (data == null) return;
        final geo = data['driverLocation'];
        if (geo is GeoPoint && (geo.latitude != 0 || geo.longitude != 0)) {
          final newPos = LatLng(geo.latitude, geo.longitude);
          final bearing = (data['driverHeading'] as num?)?.toDouble() ??
              (data['driverBearing'] as num?)?.toDouble() ??
              driverBearing.value;
          _updateDriverMarkerOnActiveMapSmoothly(newPos, bearing);
        }
      });
    }
  }

  /// Clean, standard static route loading for ended (completed or cancelled) trips without live driver location updates
  Future<void> loadEndedTripStaticRoute(BookingModel booking) async {
    stopDetailLocationStream();
    isNavigating.value = false;
    isLoadingDetailRoute.value = true;

    final LatLng pickup = booking.pickupLocation != null && booking.pickupLocation!.latitude != 0
        ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
        : const LatLng(5.6037, -0.1870);

    final LatLng dropoff = booking.dropoffLocation != null && booking.dropoffLocation!.latitude != 0
        ? LatLng(booking.dropoffLocation!.latitude, booking.dropoffLocation!.longitude)
        : LatLng(pickup.latitude + 0.015, pickup.longitude + 0.015);

    // Set static markers for Pickup & Dropoff ONLY
    final Set<Marker> staticMarkers = {
      Marker(
        markerId: const MarkerId('pickup'),
        position: pickup,
        infoWindow: InfoWindow(title: 'Pickup: ${booking.pickupAddress}'),
        icon: customPickupMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        anchor: pinAnchor,
      ),
      Marker(
        markerId: const MarkerId('dropoff'),
        position: dropoff,
        infoWindow: InfoWindow(title: 'Dropoff: ${booking.dropoffAddress}'),
        icon: customDropoffMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        anchor: pinAnchor,
      ),
    };

    // Add intermediate stops
    for (int i = 0; i < booking.stops.length; i++) {
      final stop = booking.stops[i];
      if (stop['lat'] != null && stop['lng'] != null) {
        final stopPos = LatLng((stop['lat'] as num).toDouble(), (stop['lng'] as num).toDouble());
        final stopIcon = await buildStopMarkerIcon(i + 1);
        staticMarkers.add(Marker(
          markerId: MarkerId('stop_$i'),
          position: stopPos,
          infoWindow: InfoWindow(title: 'Stop ${i + 1}: ${stop['address'] ?? ''}'),
          icon: stopIcon,
          anchor: pinAnchor,
        ));
      }
    }

    detailMarkers(staticMarkers);

    // Fetch static origin-to-destination road points (visiting intermediate stops)
    final waypointsList = booking.stops
        .where((s) => s['lat'] != null && s['lng'] != null)
        .map((s) => LatLng((s['lat'] as num).toDouble(), (s['lng'] as num).toDouble()))
        .toList();
    final routePoints = await _fetchRoutePoints(
      pickup,
      dropoff,
      waypoints: waypointsList,
    );

    final isCancelled = booking.status.toLowerCase().contains('cancel');
    final Polyline staticPolyline = Polyline(
      polylineId: const PolylineId('ended_static_route'),
      points: routePoints,
      color: isCancelled ? Colors.red.shade400 : Colors.amber.shade800,
      width: 5,
    );

    detailPolylines({staticPolyline});
    isLoadingDetailRoute.value = false;

    // Frame camera to enclose pickup, stops, dropoff, and route geometry
    if (routePoints.length >= 2) {
      _fitMapCameraToBounds([pickup, ...waypointsList, dropoff, ...routePoints]);
    } else {
      _frameStaticMapCamera(pickup, dropoff);
    }
  }

  void _frameStaticMapCamera(LatLng pickup, LatLng dropoff) {
    if (detailMapController == null) return;
    final double minLat = pickup.latitude < dropoff.latitude ? pickup.latitude : dropoff.latitude;
    final double maxLat = pickup.latitude > dropoff.latitude ? pickup.latitude : dropoff.latitude;
    final double minLng = pickup.longitude < dropoff.longitude ? pickup.longitude : dropoff.longitude;
    final double maxLng = pickup.longitude > dropoff.longitude ? pickup.longitude : dropoff.longitude;

    final bounds = LatLngBounds(
      southwest: LatLng(minLat - 0.005, minLng - 0.005),
      northeast: LatLng(maxLat + 0.005, maxLng + 0.005),
    );

    try {
      detailMapController?.animateCamera(CameraUpdate.newLatLngBounds(bounds, 50));
    } catch (_) {}
  }

  /// Recenter Active Task Map Camera onto Driver Truck Position
  void recenterCameraOnDriver(BookingModel booking) {
    isCameraLockedToDriver.value = true;
    final pos = driverLocation.value ?? const LatLng(5.6037, -0.1870);
    if (detailMapController != null) {
      try {
        if (isNavigating.value) {
          detailMapController?.animateCamera(
            CameraUpdate.newCameraPosition(
              CameraPosition(
                target: pos,
                zoom: 18.0,
                tilt: 58.0,
                bearing: driverBearing.value,
              ),
            ),
          );
        } else {
          reframeRoute(booking);
        }
      } catch (_) {}
    }
  }

  double _interpolateAngle(double start, double end, double t) {
    double diff = end - start;
    while (diff < -180) diff += 360;
    while (diff > 180) diff -= 360;
    return start + (diff * t);
  }

  void _updateDriverMarkerOnActiveMapSmoothly(LatLng targetPos, double targetBearing) {
    if (customDriverMarkerIcon == null) return;

    final startPos = driverLocation.value ?? targetPos;
    final startBearing = driverBearing.value;

    if (startPos.latitude == targetPos.latitude && startPos.longitude == targetPos.longitude) {
      return;
    }

    _activeJobAnimTimer?.cancel();

    const totalSteps = 12; // 12 steps @ 25ms = 300ms 60 FPS smooth gliding interpolation
    int currentStep = 0;

    _activeJobAnimTimer = Timer.periodic(const Duration(milliseconds: 25), (timer) {
      currentStep++;
      final double t = (currentStep / totalSteps).clamp(0.0, 1.0);

      final double lat = startPos.latitude + (targetPos.latitude - startPos.latitude) * t;
      final double lng = startPos.longitude + (targetPos.longitude - startPos.longitude) * t;
      final LatLng interpolatedPos = LatLng(lat, lng);

      final double interpolatedBearing = _interpolateAngle(startBearing, targetBearing, t);

      driverLocation.value = interpolatedPos;
      driverBearing.value = interpolatedBearing;

      final updatedDriverMarker = Marker(
        markerId: const MarkerId('driver'),
        position: interpolatedPos,
        rotation: interpolatedBearing,
        flat: true,
        anchor: const Offset(0.5, 0.5),
        infoWindow: const InfoWindow(title: 'You are here'),
        icon: customDriverMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      );

      final List<Marker> current = detailMarkers.where((m) => m.markerId.value != 'driver').toList();
      current.add(updatedDriverMarker);
      detailMarkers.assignAll(current);

      if (currentStep >= totalSteps) {
        timer.cancel();
      }
    });
  }

  double _smoothBearing(double oldBearing, double newBearing) {
    double diff = newBearing - oldBearing;
    while (diff < -180) diff += 360;
    while (diff > 180) diff -= 360;
    return oldBearing + (diff * 0.35);
  }

  void _startDriverLocationUpdates(BookingModel booking) {
    _currentTrackingBooking = booking;
    final bool highAccuracy = DriverPreferencesService.instance.highAccuracyGps.value;
    late final LocationSettings locationSettings;

    if (defaultTargetPlatform == TargetPlatform.android) {
      locationSettings = AndroidSettings(
        accuracy: highAccuracy ? LocationAccuracy.bestForNavigation : LocationAccuracy.high,
        distanceFilter: highAccuracy ? 4 : 10,
        forceLocationManager: false,
        intervalDuration: Duration(milliseconds: highAccuracy ? 1000 : 2500),
      );
    } else if (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS) {
      locationSettings = AppleSettings(
        accuracy: highAccuracy ? LocationAccuracy.bestForNavigation : LocationAccuracy.high,
        distanceFilter: highAccuracy ? 4 : 10,
        activityType: ActivityType.automotiveNavigation,
      );
    } else {
      locationSettings = LocationSettings(
        accuracy: highAccuracy ? LocationAccuracy.high : LocationAccuracy.medium,
        distanceFilter: highAccuracy ? 4 : 10,
      );
    }

    _positionSubscription?.cancel();
    _positionSubscription = Geolocator.getPositionStream(locationSettings: locationSettings).listen((Position position) async {
      // Anti-fraud: ignore spoofed/mocked GPS coordinates on mobile devices
      if (!kIsWeb && position.isMocked) {
        debugPrint('[ACTIVE JOBS GPS] Ignored mocked GPS reading');
        return;
      }

      // Ignore noisy/unreliable GPS readings (> 45m horizontal inaccuracy) that cause sudden route jumps
      if (position.accuracy > 45 && driverLocation.value != null) {
        return;
      }

      final oldPos = driverLocation.value;
      final newPos = LatLng(position.latitude, position.longitude);

      final double distMoved = oldPos != null
          ? Geolocator.distanceBetween(oldPos.latitude, oldPos.longitude, newPos.latitude, newPos.longitude)
          : 0.0;

      // Stationary noise filter: Freeze position, bearing, and route calculations when vehicle is stopped or jittering (< 3.0m or speed < 0.8 m/s)
      if (oldPos != null && (distMoved < 3.0 || position.speed < 0.8)) {
        return;
      }

      driverLocation.value = newPos;

      // Only update orientation bearing when actually moving with clear displacement (dist >= 3.5m and speed >= 1.0 m/s)
      if (distMoved >= 3.5 && position.speed >= 1.0) {
        double rawBearing = driverBearing.value;
        if (position.heading > 0 && position.headingAccuracy > 0 && position.headingAccuracy < 35) {
          rawBearing = position.heading;
        } else if (oldPos != null) {
          rawBearing = Geolocator.bearingBetween(oldPos.latitude, oldPos.longitude, newPos.latitude, newPos.longitude);
        }
        driverBearing.value = _smoothBearing(driverBearing.value, rawBearing);
      }

      // Broadcast real-time GPS location & compass heading to Firestore/RTDB for customer & fleet tracking
      try {
        if (Get.isRegistered<AuthenticationRepository>()) {
          final authRepo = Get.find<AuthenticationRepository>();
          final speedKmh = (position.speed * 3.6).clamp(0.0, 180.0);
          authRepo.updateDriverLocation(
            GeoPoint(position.latitude, position.longitude),
            heading: driverBearing.value,
            speedKmh: speedKmh,
            activeBookingId: booking.id,
            assignedTruckId: booking.assignedTruckId,
            licensePlate: booking.vehiclePlate,
            truckType: booking.truckType,
            driverName: booking.driverName,
            isBusinessOwner: _isBusinessObserverForBooking(booking),
          );
        }
      } catch (_) {}

      // Smoothly animate 3D truck marker along asphalt at 60 FPS
      _updateDriverMarkerOnActiveMapSmoothly(newPos, driverBearing.value);

      // Only animate camera during active 3D navigation when camera is locked
      if (isNavigating.value && isCameraLockedToDriver.value && detailMapController != null) {
        try {
          detailMapController?.animateCamera(
            CameraUpdate.newCameraPosition(
              CameraPosition(
                target: newPos,
                zoom: currentZoomLevel.value,
                tilt: 58.0,
                bearing: driverBearing.value,
              ),
            ),
          );
        } catch (_) {}
      }

      if (isNavigating.value) {
        _updateInAppNavigationStep(booking, oldPos, newPos);
      }

      if (detailPolylines.isEmpty) {
        if (!_isLoadingRoute) {
          loadActiveJobRoute(booking, currentPos: newPos, updateCamera: false);
        }
      } else {
        final normStatus = getNormalizedStatus(booking.status);
        final isHeadingToPickup = (normStatus == 'confirmed' || normStatus == 'onthewaytopickup');

        final pickup = (booking.pickupLocation != null && booking.pickupLocation!.latitude != 0)
            ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
            : newPos;

        final distToPickup = Geolocator.distanceBetween(
          newPos.latitude,
          newPos.longitude,
          pickup.latitude,
          pickup.longitude,
        );

        // Throttle polyline updates so the map doesn't flicker on every GPS tick (only update when moved >= 12m)
        final distFromLastPolyline = _lastPolylineUpdatePos != null
            ? Geolocator.distanceBetween(
                _lastPolylineUpdatePos!.latitude,
                _lastPolylineUpdatePos!.longitude,
                newPos.latitude,
                newPos.longitude,
              )
            : 100.0;

        if (distFromLastPolyline >= 12.0) {
          _lastPolylineUpdatePos = newPos;
          _renderActiveJobPolylinesFromCache(booking, selectedRouteOption.value);
        }

        // Only evaluate Driver->Pickup approach rerouting when:
        // 1. The trip is still in the approach phase (heading to pickup),
        // 2. The truck is NOT already inside the immediate pickup compound/arrival zone (> 180m from pickup),
        //    preventing Google Directions from snapping a nearby off-road/compound GPS point to a neighboring
        //    street and drawing a huge 500m+ loop around the block every few seconds!
        // 3. The truck is actively moving (speed >= 1.5 m/s and distMoved >= 8m) and clearly off-route (> 65m),
        // 4. At least 45 seconds have passed since the last reroute check.
        if (isHeadingToPickup && distToPickup > 180.0 && distMoved >= 8.0 && position.speed >= 1.5) {
          final cachedApproach = _lastApproachRoutePointsByBookingId[booking.id] ?? _lastApproachRoutePoints;
          final double perpDist = cachedApproach.length >= 2
              ? _getPerpendicularDistanceToRoute(newPos, cachedApproach)
              : double.infinity;

          final bool cooldownPassed = _lastRerouteTime == null ||
              DateTime.now().difference(_lastRerouteTime!).inSeconds >= 45;

          if ((cachedApproach.length <= 2 || perpDist > 65.0) && !_isRerouting && cooldownPassed) {
            _isRerouting = true;
            _lastRerouteTime = DateTime.now();
            try {
              final approachDirs = await fetchRealGoogleDirectionsWithTraffic(origin: newPos, destination: pickup);
              List<LatLng> freshApproach = approachDirs.isNotEmpty
                  ? approachDirs.first.points
                  : await _fetchRoutePoints(newPos, pickup, bookingId: booking.id);
              if (freshApproach.length > 2) {
                final double routeLen = _calculatePolylineDistanceMeters(freshApproach);
                // Sanity check: When relatively close to pickup (< 600m), reject bizarre long detour loops (> 2.8x direct distance + 150m)
                final bool isSensibleRoute = distToPickup > 600.0 || routeLen <= (distToPickup * 2.8 + 150.0);
                if (isSensibleRoute) {
                  _lastApproachRoutePointsByBookingId[booking.id] = freshApproach;
                  _lastApproachRoutePoints = freshApproach;
                  _lastPolylineUpdatePos = newPos;
                  _renderActiveJobPolylinesFromCache(booking, selectedRouteOption.value);
                }
              }
            } catch (_) {
            } finally {
              _isRerouting = false;
            }
          }
        }
      }
    });
  }

  double _calculatePolylineDistanceMeters(List<LatLng> points) {
    if (points.length < 2) return 0.0;
    double total = 0.0;
    for (int i = 0; i < points.length - 1; i++) {
      total += Geolocator.distanceBetween(
        points[i].latitude,
        points[i].longitude,
        points[i + 1].latitude,
        points[i + 1].longitude,
      );
    }
    return total;
  }

  void stopDetailLocationStream() {
    _currentTrackingBooking = null;
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _remoteTruckRtdbSub?.cancel();
    _remoteTruckRtdbSub = null;
    _remoteBookingLocSub?.cancel();
    _remoteBookingLocSub = null;
  }

  void refreshLocationStreamAccuracy() {
    if (_currentTrackingBooking != null && _positionSubscription != null) {
      _positionSubscription?.cancel();
      _startDriverLocationUpdates(_currentTrackingBooking!);
    }
  }

  String _getCacheKey(LatLng origin, LatLng destination, [List<LatLng> waypoints = const []]) {
    return WebRoadRoutingHelper.buildCacheKey(origin, destination, waypoints);
  }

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

  List<LatLng> _getSmartApproachPoints(BookingModel booking, LatLng driverPos, LatLng pickup) {
    final cached = _lastApproachRoutePointsByBookingId[booking.id] ?? _lastApproachRoutePoints;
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

      if (minPerpDist <= 35.0) {
        final remaining = cached.sublist(bestSegmentIndex + 1);
        if (remaining.isNotEmpty) {
          return [driverPos, bestSnapPoint, ...remaining];
        }
        return [driverPos, bestSnapPoint, cached.last];
      }

      return [driverPos, ...cached];
    }
    return [driverPos, pickup];
  }

  Future<List<LatLng>> _fetchRoutePoints(
    LatLng origin,
    LatLng destination, {
    List<LatLng> waypoints = const [],
    String? bookingId,
  }) async {
    final cacheKey = _getCacheKey(origin, destination, waypoints);
    if (_routeCache.containsKey(cacheKey) && _routeCache[cacheKey]!.isNotEmpty) {
      final cachedPoints = _routeCache[cacheKey]!;
      if (bookingId != null && cachedPoints.length > 2) {
        _lastApproachRoutePointsByBookingId[bookingId] = cachedPoints;
      }
      _lastApproachRoutePoints = cachedPoints;
      return cachedPoints;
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

      final fallbackCurved = WebRoadRoutingHelper.generateMultiStopCurvedWaypoints(
        origin,
        destination,
        waypoints,
      );
      _routeCache[cacheKey] = fallbackCurved;
      _lastApproachRoutePoints = fallbackCurved;
      return fallbackCurved;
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
      final response = await http.get(url).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'OK' && data['routes'] != null && (data['routes'] as List).isNotEmpty) {
          final routeData = data['routes'][0];
          final PolylinePoints polylinePoints = PolylinePoints();

          // Prefer high-resolution step-by-step road polylines over simplified overview_polyline
          final List<LatLng> fullDetailedPoints = [];
          final legs = routeData['legs'] as List? ?? [];
          for (var leg in legs) {
            if (leg['steps'] != null) {
              for (var step in leg['steps']) {
                final stepPolyline = step['polyline']?['points'] as String? ?? '';
                if (stepPolyline.isNotEmpty) {
                  final stepPoints = polylinePoints
                      .decodePolyline(stepPolyline)
                      .map((p) => LatLng(p.latitude, p.longitude))
                      .toList();
                  fullDetailedPoints.addAll(stepPoints);
                }
              }
            }
          }

          List<LatLng> roadPoints;
          if (fullDetailedPoints.isNotEmpty) {
            roadPoints = fullDetailedPoints;
          } else {
            final encodedPoints = routeData['overview_polyline']['points'] as String;
            final decodedPoints = polylinePoints.decodePolyline(encodedPoints);
            roadPoints = decodedPoints.map((p) => LatLng(p.latitude, p.longitude)).toList();
          }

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
        print('Error fetching real driving route points: $e');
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

    // Return cached road points for this booking if available instead of a straight line
    if (bookingId != null && _lastApproachRoutePointsByBookingId.containsKey(bookingId)) {
      return _lastApproachRoutePointsByBookingId[bookingId]!;
    }
    if (_lastApproachRoutePoints.isNotEmpty) {
      return _lastApproachRoutePoints;
    }

    return WebRoadRoutingHelper.generateMultiStopCurvedWaypoints(
      origin,
      destination,
      waypoints,
    );
  }

  /// Fetch REAL Google Directions API results with departure_time=now & step-by-step traffic segments
  Future<List<RealRouteResult>> fetchRealGoogleDirectionsWithTraffic({
    required LatLng origin,
    required LatLng destination,
    List<LatLng> waypoints = const [],
  }) async {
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
    sb.write('&departure_time=now&traffic_model=best_guess&alternatives=true');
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
      final response = await http.get(url);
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
                  final stepPolyline = step['polyline']?['points'] as String? ?? '';
                  final stepPoints = polylinePoints
                      .decodePolyline(stepPolyline)
                      .map((p) => LatLng(p.latitude, p.longitude))
                      .toList();

                  if (stepPoints.length >= 2) {
                    fullDetailedPoints.addAll(stepPoints);
                    int stepDist = step['distance']?['value'] as int? ?? 0;
                    int stepDur = step['duration']?['value'] as int? ?? 1;
                    double speedKmh = (stepDist / (stepDur > 0 ? stepDur : 1)) * 3.6;

                    int stepTrafficDur = stepDur;
                    if (step['duration_in_traffic'] != null) {
                      stepTrafficDur = step['duration_in_traffic']?['value'] as int? ?? stepDur;
                    }

                    int stepDelay = (stepTrafficDur - stepDur).clamp(0, 3600);
                    double speedRatio = stepDur > 0 ? (stepTrafficDur / stepDur) : 1.0;

                    Color segmentColor;
                    if ((speedRatio >= 1.7 || (speedKmh < 18 && stepDist > 60)) && legDelay > 120) {
                      segmentColor = const Color(0xFFEF4444); // Crimson Red
                    } else if ((speedRatio >= 1.3 || (speedKmh < 30 && stepDist > 60)) && legDelay > 60) {
                      segmentColor = const Color(0xFFF5AB02); // Amber Yellow
                    } else {
                      segmentColor = const Color(0xFF10B981); // Emerald Green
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

            final List<LatLng> routePoints = fullDetailedPoints.isNotEmpty ? fullDetailedPoints : latLngs;

            // Strictly verify that candidate route physically passes through all intermediate stops
            if (waypoints.isNotEmpty &&
                !WebRoadRoutingHelper.routeTraversesAllWaypoints(routePoints, waypoints)) {
              continue;
            }

            // Seamless Endpoint Snapping: Guarantee the polyline starts at origin and ends at destination
            // Connects 100% cleanly without floating gaps, even if pins are located inside compounds/ports off-road.
            WebRoadRoutingHelper.snapEndpoints(routePoints, origin, destination, segments);

            if (segments.isEmpty && routePoints.length >= 2) {
              segments.add(RouteStepSegment(
                points: routePoints,
                color: const Color(0xFF10B981),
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
              trafficColor = const Color(0xFF10B981);
            } else if (totalDelaySeconds <= 300) {
              final mins = (totalDelaySeconds / 60).round();
              trafficStatus = 'Low Traffic (+$mins min delay)';
              trafficColor = const Color(0xFFF5AB02);
            } else {
              final mins = (totalDelaySeconds / 60).round();
              trafficStatus = 'Heavy Traffic (+$mins min delay)';
              trafficColor = const Color(0xFFEF4444);
            }

            results.add(
              RealRouteResult(
                points: routePoints,
                stepSegments: segments,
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
        print('Error fetching active job real directions: $e');
      }
    }

    final osrmFallback = await WebRoadRoutingHelper.fetchOsrmRealRoutes(
      origin: origin,
      destination: destination,
      waypoints: waypoints,
    );
    if (osrmFallback.isNotEmpty) {
      return osrmFallback;
    }

    return WebRoadRoutingHelper.buildOfflineCurvedRealRoutes(
      origin: origin,
      destination: destination,
      waypoints: waypoints,
    );
  }

  void selectRouteOption(BookingModel booking, int index) {
    DriverPreferencesService.instance.triggerHaptic(selection: true);
    if (realRouteResults.isEmpty) return;

    final selectedIndex = index.clamp(0, realRouteResults.length - 1);
    selectedRouteOption.value = selectedIndex;

    final activeRoute = realRouteResults[selectedIndex];
    detailDistance.value = activeRoute.distanceText;
    detailDuration.value = activeRoute.durationInTrafficText;
    trafficCondition.value = activeRoute.trafficStatus;

    speakInstruction('Switched to ${activeRoute.routeSummary}. ${activeRoute.durationInTrafficText} in current traffic.');

    // Instantly update active route polylines in memory without re-fetching network
    _renderActiveJobPolylinesFromCache(booking, selectedIndex);
  }

  void _renderActiveJobPolylinesFromCache(BookingModel booking, int selectedIndex) {
    if (realRouteResults.isEmpty) return;

    final newPolylines = <Polyline>{};
    final liveDriverPos = driverLocation.value ?? const LatLng(5.6037, -0.1870);
    final rawPickup = (booking.pickupLocation != null && booking.pickupLocation!.latitude != 0)
        ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
        : liveDriverPos;
    final rawDropoff = (booking.dropoffLocation != null && booking.dropoffLocation!.latitude != 0)
        ? LatLng(booking.dropoffLocation!.latitude, booking.dropoffLocation!.longitude)
        : LatLng(rawPickup.latitude + 0.015, rawPickup.longitude + 0.015);

    final activeRoute = realRouteResults[selectedIndex.clamp(0, realRouteResults.length - 1)];
    final LatLng snappedPickup = activeRoute.points.isNotEmpty ? activeRoute.points.first : rawPickup;
    final LatLng snappedDropoff = activeRoute.points.isNotEmpty ? activeRoute.points.last : rawDropoff;

    final List<LatLng> approachPoints = _getSmartApproachPoints(booking, liveDriverPos, snappedPickup);

    final normStatus = getNormalizedStatus(booking.status);
    final isHeadingToPickup = (normStatus == 'confirmed' || normStatus == 'onthewaytopickup');

    if (isHeadingToPickup && approachPoints.length >= 2) {
      const pickupCasingZ = 25;
      const pickupLineZ = 26;

      newPolylines.add(
        Polyline(
          polylineId: PolylineId('casing_driver_pickup_${booking.id}'),
          points: approachPoints,
          color: const Color(0xFF0F172A),
          width: 8,
          zIndex: pickupCasingZ,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ),
      );
      newPolylines.add(
        Polyline(
          polylineId: PolylineId('driver_pickup_${booking.id}'),
          points: approachPoints,
          color: const Color(0xFF2563EB),
          width: 5,
          zIndex: pickupLineZ,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
        ),
      );
    }

    // Access connectors for off-road compounds (Uber-Style)
    final double distToRawPickup = Geolocator.distanceBetween(
      snappedPickup.latitude, snappedPickup.longitude,
      rawPickup.latitude, rawPickup.longitude,
    );
    if (distToRawPickup > 12.0) {
      newPolylines.add(
        Polyline(
          polylineId: PolylineId('pickup_access_${booking.id}'),
          points: [snappedPickup, rawPickup],
          color: const Color(0xFF10B981).withValues(alpha: 0.70),
          width: 3,
          patterns: [PatternItem.dash(10), PatternItem.gap(6)],
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
          zIndex: 10,
        ),
      );
    }

    final double distToRawDropoff = Geolocator.distanceBetween(
      snappedDropoff.latitude, snappedDropoff.longitude,
      rawDropoff.latitude, rawDropoff.longitude,
    );
    if (distToRawDropoff > 12.0) {
      newPolylines.add(
        Polyline(
          polylineId: PolylineId('dropoff_access_${booking.id}'),
          points: [snappedDropoff, rawDropoff],
          color: const Color(0xFFEF4444).withValues(alpha: 0.70),
          width: 3,
          patterns: [PatternItem.dash(10), PatternItem.gap(6)],
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
          zIndex: 10,
        ),
      );
    }

    final cargoCasingZ = isHeadingToPickup ? 5 : 25;
    final cargoSegmentBaseZ = isHeadingToPickup ? 6 : 26;

    for (int i = 0; i < realRouteResults.length; i++) {
      final route = realRouteResults[i];
      final isSelected = (i == selectedIndex);

      if (isSelected) {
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
                onTap: () => selectRouteOption(booking, i),
              ),
            );
          }
        }
      } else {
        newPolylines.add(
          Polyline(
            polylineId: PolylineId('real_route_$i'),
            points: route.points,
            color: const Color(0xFF64748B).withValues(alpha: 0.55),
            width: 4,
            zIndex: 2,
            jointType: JointType.round,
            consumeTapEvents: true,
            onTap: () => selectRouteOption(booking, i),
          ),
        );
      }
    }

    detailPolylines(newPolylines);
  }

  Future<void> loadActiveJobRoute(BookingModel booking, {LatLng? currentPos, bool updateCamera = true}) async {
    _isLoadingRoute = true;
    isLoadingDetailRoute.value = true;

    try {
      LatLng driverPos;
      if (currentPos != null) {
        driverPos = currentPos;
      } else if (driverLocation.value != null) {
        driverPos = driverLocation.value!;
      } else {
        LatLng? resolved;
        try {
          Position pos = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high,
            timeLimit: const Duration(seconds: 4),
          );
          resolved = LatLng(pos.latitude, pos.longitude);
        } catch (_) {
          try {
            final lastPos = await Geolocator.getLastKnownPosition();
            if (lastPos != null) {
              resolved = LatLng(lastPos.latitude, lastPos.longitude);
            }
          } catch (_) {}
        }
        if (resolved == null && Get.isRegistered<DriverDashboardController>()) {
          resolved = Get.find<DriverDashboardController>().currentPosition.value;
        }
        driverPos = resolved ?? const LatLng(5.6037, -0.1870);
        driverLocation.value = driverPos;
      }

      final LatLng pickup = booking.pickupLocation != null && booking.pickupLocation!.latitude != 0
          ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
          : driverPos;

      final LatLng dropoff = booking.dropoffLocation != null && booking.dropoffLocation!.latitude != 0
          ? LatLng(booking.dropoffLocation!.latitude, booking.dropoffLocation!.longitude)
          : LatLng(pickup.latitude + 0.015, pickup.longitude + 0.015);

      if (customDriverMarkerIcon == null) {
        customDriverMarkerIcon = await _buildDriverLocationMarker();
      }

      // Update markers with ultra-sharp custom pin descriptors
      final Map<String, Marker> newMarkers = {
        'driver': Marker(
          markerId: const MarkerId('driver'),
          position: driverPos,
          rotation: driverBearing.value,
          flat: true,
          anchor: const Offset(0.5, 0.5),
          infoWindow: const InfoWindow(title: 'You are here'),
          icon: customDriverMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
        ),
        'pickup': Marker(
          markerId: const MarkerId('pickup'),
          position: pickup,
          infoWindow: InfoWindow(title: 'Pickup: ${booking.pickupAddress}'),
          icon: customPickupMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
          anchor: pinAnchor,
        ),
        'dropoff': Marker(
          markerId: const MarkerId('dropoff'),
          position: dropoff,
          infoWindow: InfoWindow(title: 'Dropoff: ${booking.dropoffAddress}'),
          icon: customDropoffMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          anchor: pinAnchor,
        ),
      };

      // Add intermediate stops
      for (int i = 0; i < booking.stops.length; i++) {
        final stop = booking.stops[i];
        if (stop['lat'] != null && stop['lng'] != null) {
          final stopPos = LatLng((stop['lat'] as num).toDouble(), (stop['lng'] as num).toDouble());
          final stopIcon = await buildStopMarkerIcon(i + 1);
          newMarkers['stop_$i'] = Marker(
            markerId: MarkerId('stop_$i'),
            position: stopPos,
            infoWindow: InfoWindow(title: 'Stop ${i + 1}: ${stop['address'] ?? ''}'),
            icon: stopIcon,
            anchor: pinAnchor,
          );
        }
      }

      // Extract intermediate stops as strict waypoints
      final List<LatLng> waypointsList = booking.stops
          .where((s) => s['lat'] != null && s['lng'] != null)
          .map((s) => LatLng((s['lat'] as num).toDouble(), (s['lng'] as num).toDouble()))
          .toList();

      final double distDriverToPickup = Geolocator.distanceBetween(
        driverPos.latitude,
        driverPos.longitude,
        pickup.latitude,
        pickup.longitude,
      );

      // When the driver is already inside the immediate pickup compound/zone (<= 140m),
      // skip fetching a multi-street road loop and use a direct stable approach line.
      final Future<List<RealRouteResult>> approachFuture = distDriverToPickup <= 140.0
          ? Future.value(const <RealRouteResult>[])
          : fetchRealGoogleDirectionsWithTraffic(origin: driverPos, destination: pickup);
      final cargoFuture = fetchRealGoogleDirectionsWithTraffic(
        origin: pickup,
        destination: dropoff,
        waypoints: waypointsList,
      );

      final approachDirections = await approachFuture;
      final List<LatLng> driverToPickupRoad = distDriverToPickup <= 140.0
          ? <LatLng>[driverPos, pickup]
          : (approachDirections.isNotEmpty
              ? approachDirections.first.points
              : await _fetchRoutePoints(driverPos, pickup, bookingId: booking.id));
      final realDirections = await cargoFuture;

      if (driverToPickupRoad.length > 2) {
        final double roadLen = _calculatePolylineDistanceMeters(driverToPickupRoad);
        if (distDriverToPickup > 600.0 || roadLen <= (distDriverToPickup * 2.8 + 150.0)) {
          _lastApproachRoutePointsByBookingId[booking.id] = driverToPickupRoad;
          _lastApproachRoutePoints = driverToPickupRoad;
        }
      }

      if (realDirections.isNotEmpty) {
        realRouteResults.value = realDirections;
        final selectedIndex = selectedRouteOption.value.clamp(0, realDirections.length - 1);
        final activeRoute = realDirections[selectedIndex];

        detailDistance.value = activeRoute.distanceText;
        detailDuration.value = activeRoute.durationInTrafficText;
        trafficCondition.value = activeRoute.trafficStatus;

        final LatLng snappedPickup = activeRoute.points.isNotEmpty ? activeRoute.points.first : pickup;
        final LatLng snappedDropoff = activeRoute.points.isNotEmpty ? activeRoute.points.last : dropoff;

        if (driverToPickupRoad.isNotEmpty) {
          driverToPickupRoad[driverToPickupRoad.length - 1] = snappedPickup;
        }

        // Snap Pickup & Dropoff markers to the exact endpoints of the calculated road route
        newMarkers['pickup'] = Marker(
          markerId: const MarkerId('pickup'),
          position: snappedPickup,
          infoWindow: InfoWindow(title: 'Pickup: ${booking.pickupAddress}'),
          icon: customPickupMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
          anchor: pinAnchor,
        );

        newMarkers['dropoff'] = Marker(
          markerId: const MarkerId('dropoff'),
          position: snappedDropoff,
          infoWindow: InfoWindow(title: 'Dropoff: ${booking.dropoffAddress}'),
          icon: customDropoffMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          anchor: pinAnchor,
        );

        // Snap intermediate stops cleanly to the road polyline
        for (int i = 0; i < booking.stops.length; i++) {
          final stop = booking.stops[i];
          if (stop['lat'] != null && stop['lng'] != null) {
            final rawStopPos = LatLng((stop['lat'] as num).toDouble(), (stop['lng'] as num).toDouble());
            final stopPos = _findClosestPointOnPolyline(rawStopPos, activeRoute.points);
            final stopIcon = await buildStopMarkerIcon(i + 1);
            newMarkers['stop_$i'] = Marker(
              markerId: MarkerId('stop_$i'),
              position: stopPos,
              infoWindow: InfoWindow(title: 'Stop ${i + 1}: ${stop['address'] ?? ''}'),
              icon: stopIcon,
              anchor: pinAnchor,
            );
          }
        }

        // Add Midpoint Callout Badges
        for (int i = 0; i < realDirections.length; i++) {
          final route = realDirections[i];
          final isSelected = (i == selectedIndex);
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
            onTap: () => selectRouteOption(booking, i),
          );
        }

        detailMarkers.assignAll(newMarkers.values);

        // Render Polylines consistently using the unified cache renderer
        _lastPolylineUpdatePos = driverPos;
        _renderActiveJobPolylinesFromCache(booking, selectedIndex);

        if (updateCamera && !isNavigating.value && detailMapController != null) {
          final approachPoints = _getSmartApproachPoints(booking, driverPos, snappedPickup);
          _fitMapCameraToBounds([driverPos, ...approachPoints, ...activeRoute.points, snappedPickup, snappedDropoff]);
        }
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

        newMarkers['pickup'] = Marker(
          markerId: const MarkerId('pickup'),
          position: fallbackSnappedPickup,
          infoWindow: InfoWindow(title: 'Pickup: ${booking.pickupAddress}'),
          icon: customPickupMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
          anchor: pinAnchor,
        );

        newMarkers['dropoff'] = Marker(
          markerId: const MarkerId('dropoff'),
          position: fallbackSnappedDropoff,
          infoWindow: InfoWindow(title: 'Dropoff: ${booking.dropoffAddress}'),
          icon: customDropoffMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          anchor: pinAnchor,
        );

        detailMarkers.assignAll(newMarkers.values);
        final approachPoints = _getSmartApproachPoints(booking, driverPos, fallbackSnappedPickup);

        final normStatus = getNormalizedStatus(booking.status);
        final isHeadingToPickup = (normStatus == 'confirmed' || normStatus == 'onthewaytopickup');

        final newPolylines = <Polyline>{
          Polyline(
            polylineId: PolylineId('casing_driver_pickup_${booking.id}'),
            points: approachPoints,
            color: isHeadingToPickup ? const Color(0xFF0F172A) : const Color(0xFF002244),
            width: isHeadingToPickup ? 10 : 7,
            zIndex: isHeadingToPickup ? 25 : 3,
            jointType: JointType.round,
            startCap: Cap.roundCap,
            endCap: Cap.roundCap,
          ),
          Polyline(
            polylineId: PolylineId('driver_pickup_${booking.id}'),
            points: approachPoints,
            color: isHeadingToPickup ? const Color(0xFF00E5FF) : const Color(0xFF0088FF),
            width: isHeadingToPickup ? 7 : 4,
            zIndex: isHeadingToPickup ? 26 : 4,
            jointType: JointType.round,
            startCap: Cap.roundCap,
            endCap: Cap.roundCap,
          ),
          Polyline(
            polylineId: PolylineId('casing_primary_route_${booking.id}'),
            points: fallbackPickupDropoff,
            color: const Color(0xFF1A1A1A),
            width: 8,
            jointType: JointType.round,
          ),
          Polyline(
            polylineId: PolylineId('primary_route_${booking.id}'),
            points: fallbackPickupDropoff,
            color: const Color(0xFF10B981), // Emerald Green
            width: 6,
            jointType: JointType.round,
          ),
        };

        detailPolylines(newPolylines);

        if (updateCamera && !isNavigating.value && detailMapController != null) {
          _fitMapCameraToBounds([driverPos, ...approachPoints, ...fallbackPickupDropoff, pickup, dropoff]);
        }
      }
    } finally {
      _isLoadingRoute = false;
      isLoadingDetailRoute.value = false;
    }
  }

  void startInAppNavigation(BookingModel booking) {
    DriverPreferencesService.instance.triggerHaptic(heavy: true);
    isNavigating.value = true;

    final driverPos = driverLocation.value ?? const LatLng(5.6037, -0.1870);
    final pickup = booking.pickupLocation != null && booking.pickupLocation!.latitude != 0
        ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
        : driverPos;

    double initialBearing = Geolocator.bearingBetween(
        driverPos.latitude, driverPos.longitude, pickup.latitude, pickup.longitude);

    detailMapController?.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: driverPos,
          zoom: 17.8,
          tilt: 58.0,
          bearing: initialBearing,
        ),
      ),
    );

    currentInstruction.value = 'Head to Pickup: ${booking.pickupAddress}';
    nextManeuverIcon.value = Iconsax.location;

    double distMeters = Geolocator.distanceBetween(
        driverPos.latitude, driverPos.longitude, pickup.latitude, pickup.longitude);

    if (distMeters >= 1000) {
      nextManeuverDistance.value = '${(distMeters / 1000).toStringAsFixed(1)} km';
    } else {
      nextManeuverDistance.value = '${distMeters.round()} m';
    }

    speakInstruction('Starting trip navigation to pickup location. Drive safely.');
  }

  void exitInAppNavigation(BookingModel booking) {
    DriverPreferencesService.instance.triggerHaptic(selection: true);
    isNavigating.value = false;
    try {
      flutterTts.stop();
    } catch (_) {}

    reframeRoute(booking);
  }

  void reframeRoute(BookingModel booking) {
    DriverPreferencesService.instance.triggerHaptic(selection: true);
    final driverPos = driverLocation.value ?? const LatLng(5.6037, -0.1870);
    final pickup = booking.pickupLocation != null ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude) : driverPos;
    final dropoff = booking.dropoffLocation != null ? LatLng(booking.dropoffLocation!.latitude, booking.dropoffLocation!.longitude) : pickup;
    final stopPoints = booking.stops
        .where((s) => s['lat'] != null && s['lng'] != null)
        .map((s) => LatLng((s['lat'] as num).toDouble(), (s['lng'] as num).toDouble()))
        .toList();
    final approachPoints = _getSmartApproachPoints(booking, driverPos, pickup);
    final cargoPoints = realRouteResults.isNotEmpty
        ? realRouteResults[selectedRouteOption.value.clamp(0, realRouteResults.length - 1)].points
        : const <LatLng>[];

    _fitMapCameraToBounds([driverPos, ...approachPoints, ...cargoPoints, pickup, ...stopPoints, dropoff]);
  }

  void _updateInAppNavigationStep(BookingModel booking, LatLng? oldPos, LatLng newPos) async {
    final pickup = (booking.pickupLocation != null && booking.pickupLocation!.latitude != 0)
        ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
        : newPos;

    double bearing = 0.0;
    if (oldPos != null) {
      bearing = Geolocator.bearingBetween(oldPos.latitude, oldPos.longitude, newPos.latitude, newPos.longitude);
    } else {
      bearing = Geolocator.bearingBetween(newPos.latitude, newPos.longitude, pickup.latitude, pickup.longitude);
    }

    // Smoothly follow driver in 3D camera view only if camera is locked (preserving user's zoom level)
    if (isCameraLockedToDriver.value && detailMapController != null) {
      try {
        final currentZoom = await detailMapController?.getZoomLevel() ?? 17.8;
        detailMapController?.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(
              target: newPos,
              zoom: currentZoom,
              tilt: 58.0,
              bearing: bearing,
            ),
          ),
        );
      } catch (_) {}
    }

    double distToPickup = Geolocator.distanceBetween(newPos.latitude, newPos.longitude, pickup.latitude, pickup.longitude);

    if (distToPickup > 50) {
      nextManeuverIcon.value = Iconsax.location;
      if (distToPickup >= 1000) {
        nextManeuverDistance.value = '${(distToPickup / 1000).toStringAsFixed(1)} km';
      } else {
        nextManeuverDistance.value = '${distToPickup.round()} m';
      }
      currentInstruction.value = 'Head to Pickup: ${booking.pickupAddress}';

      if (distToPickup < 300 && distToPickup > 200) {
        speakInstruction('In 200 meters, arrive at pickup location.');
      }
    } else {
      nextManeuverIcon.value = Iconsax.location_tick;
      nextManeuverDistance.value = 'Arriving';
      currentInstruction.value = 'Arriving at Pickup Location';
      speakInstruction('You have arrived at the pickup location.');
    }
  }

  void _fitMapCameraToBounds(List<LatLng> coordinates) {
    if (coordinates.isEmpty || detailMapController == null) return;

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

    detailMapController?.animateCamera(CameraUpdate.newLatLngBounds(bounds, 70));
  }

  /// Automatically fetch active tasks with retry logic for fresh cold app launches
  void fetchActiveJobs({bool forceRefresh = false}) {
    final storage = GetStorage();
    final isCompanyDriver = storage.read('is_company_driver') == true;
    final companyDriverId = (storage.read('company_driver_id') ?? '').toString();

    if (isCompanyDriver && companyDriverId.isNotEmpty) {
      final scopeKey = 'company:$companyDriverId';
      if (!forceRefresh && _subscribedScopeKey == scopeKey && _activeSubscription != null) {
        return;
      }
      _subscribeToCompanyDriverActiveJobs(companyDriverId, scopeKey);
      return;
    }

    final driverId = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid;

    if (driverId != null && driverId.isNotEmpty) {
      final scopeKey = 'driver:$driverId';
      if (!forceRefresh && _subscribedScopeKey == scopeKey && _activeSubscription != null) {
        return;
      }
      _subscribeToActiveJobs(driverId, scopeKey);
    } else {
      if (activeBookings.isEmpty && completedBookings.isEmpty && cancelledBookings.isEmpty) {
        isLoading.value = true;
      }

      // Safety timeout to guarantee the loader never hangs indefinitely
      Future.delayed(const Duration(seconds: 3), () {
        if (isLoading.value && activeBookings.isEmpty) {
          isLoading.value = false;
        }
      });

      // Retry subscription every 800ms for up to 3 seconds until auth resolves on cold launch
      int attempts = 0;
      Timer.periodic(const Duration(milliseconds: 800), (timer) {
        attempts++;
        final retryId = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid;
        if (retryId != null && retryId.isNotEmpty) {
          timer.cancel();
          fetchActiveJobs(forceRefresh: forceRefresh);
        } else if (attempts >= 4) {
          timer.cancel();
          if (activeBookings.isEmpty) {
            isLoading.value = false;
          }
        }
      });
    }
  }

  void _subscribeToCompanyDriverActiveJobs(String companyDriverId, String scopeKey) {
    if (activeBookings.isEmpty && completedBookings.isEmpty && cancelledBookings.isEmpty) {
      isLoading.value = true;
    }
    _subscribedScopeKey = scopeKey;
    _activeSubscription?.cancel();
    _cancelledSubscription?.cancel();

    final storage = GetStorage();
    final bookingRepo = Get.isRegistered<BookingRepository>() ? Get.find<BookingRepository>() : Get.put(BookingRepository());

    _activeSubscription = FirebaseFirestore.instance
        .collection('bookings')
        .where('assignedDriverId', isEqualTo: companyDriverId)
        .snapshots()
        .listen(
      (snapshot) {
        final companyTruckId = (storage.read('company_driver_truck_id') ?? '').toString();
        final companyTruckPlate = (storage.read('company_driver_truck_plate') ?? '').toString();
        final companyDriverPhone = (storage.read('company_driver_phone') ?? '').toString();
        final currentBookingId = (storage.read('company_driver_current_booking_id') ?? '').toString();

        _driverBookingsRaw = snapshot.docs
            .map((doc) {
              try {
                return BookingModel.fromSnapshot(doc);
              } catch (_) {
                return null;
              }
            })
            .whereType<BookingModel>()
            .where((b) {
              return bookingRepo.isBookingAssignedToCompanyDriver(
                b,
                companyDriverId: companyDriverId,
                companyTruckId: companyTruckId,
                companyTruckPlate: companyTruckPlate,
                companyDriverPhone: companyDriverPhone,
                currentBookingId: currentBookingId,
              );
            })
            .toList();

        _rebuildCategorizedBookings();
        isLoading.value = false;
      },
      onError: (error) {
        if (kDebugMode) {
          print('Error listening for company driver active jobs: $error');
        }
        if (activeBookings.isEmpty) {
          isLoading.value = false;
        }
      },
    );

    // Stream cancelled/released trips from driver's private subcollection
    _cancelledSubscription = bookingRepo.getDriverCancelledBookingsStream().listen(
      (cancelledList) {
        _cancelledHistoryRaw = cancelledList;
        _rebuildCategorizedBookings(persistCache: false);
      },
      onError: (error) {
        if (kDebugMode) {
          debugPrint('Error listening for company driver cancelled jobs: $error');
        }
      },
    );
  }

  void _subscribeToActiveJobs(String driverId, String scopeKey) {
    if (activeBookings.isEmpty && completedBookings.isEmpty && cancelledBookings.isEmpty) {
      isLoading.value = true;
    }
    _subscribedScopeKey = scopeKey;
    _activeSubscription?.cancel();
    _cancelledSubscription?.cancel();

    final bookingRepo = Get.isRegistered<BookingRepository>() ? Get.find<BookingRepository>() : Get.put(BookingRepository());

    _activeSubscription = FirebaseFirestore.instance
        .collection('bookings')
        .where('driverId', isEqualTo: driverId)
        .snapshots()
        .listen(
      (snapshot) {
        _driverBookingsRaw = snapshot.docs
            .map((doc) {
              try {
                return BookingModel.fromSnapshot(doc);
              } catch (_) {
                return null;
              }
            })
            .whereType<BookingModel>()
            .toList();

        _rebuildCategorizedBookings();
        isLoading.value = false;
      },
      onError: (error) {
        if (kDebugMode) {
          print('Error listening for active jobs: $error');
        }
        if (activeBookings.isEmpty) {
          isLoading.value = false;
        }
      },
    );

    // Stream cancelled/released trips from driver's private subcollection
    _cancelledSubscription = bookingRepo.getDriverCancelledBookingsStream().listen(
      (cancelledList) {
        _cancelledHistoryRaw = cancelledList;
        _rebuildCategorizedBookings(persistCache: false);
      },
      onError: (error) {
        if (kDebugMode) {
          debugPrint('Error listening for cancelled jobs: $error');
        }
      },
    );
  }

  /// Calculate distance in meters to pickup location
  double getDistanceToPickupMeters(BookingModel booking) {
    final driverPos = driverLocation.value;
    final pickup = booking.pickupLocation;
    if (driverPos == null || pickup == null || (pickup.latitude == 0 && pickup.longitude == 0)) {
      return double.infinity;
    }
    return Geolocator.distanceBetween(
      driverPos.latitude,
      driverPos.longitude,
      pickup.latitude,
      pickup.longitude,
    );
  }

  /// Calculate distance in meters to dropoff location
  double getDistanceToDropoffMeters(BookingModel booking) {
    final driverPos = driverLocation.value;
    final dropoff = booking.dropoffLocation;
    if (driverPos == null || dropoff == null || (dropoff.latitude == 0 && dropoff.longitude == 0)) {
      return double.infinity;
    }
    return Geolocator.distanceBetween(
      driverPos.latitude,
      driverPos.longitude,
      dropoff.latitude,
      dropoff.longitude,
    );
  }

  double get pickupGeofenceMeters => GeofenceConfigService.instance.pickupRadiusMeters.value;

  double get dropoffGeofenceMeters => GeofenceConfigService.instance.dropoffRadiusMeters.value;

  /// Check if driver is within configured geofence radius of pickup location
  bool isWithinPickupGeofence(BookingModel booking) {
    final dist = getDistanceToPickupMeters(booking);
    if (dist == double.infinity) return false;
    return dist <= pickupGeofenceMeters;
  }

  /// Check if driver is within configured geofence radius of dropoff location
  bool isWithinDropoffGeofence(BookingModel booking) {
    final dist = getDistanceToDropoffMeters(booking);
    if (dist == double.infinity) return false;
    return dist <= dropoffGeofenceMeters;
  }

  /// Verify if driver is within configured geofence range of origin/destination before stage update
  Future<bool> verifyProximityForStageUpdate(BookingModel booking, String nextStatus) async {
    final geofenceCfg = GeofenceConfigService.instance;
    final double maxPickupMeters = geofenceCfg.pickupRadiusMeters.value;
    final double maxDropoffMeters = geofenceCfg.dropoffRadiusMeters.value;
    final normTarget = getNormalizedStatus(nextStatus);

    // 1. Check Location Services (GPS) Enabled
    bool serviceEnabled = false;
    try {
      serviceEnabled = await Geolocator.isLocationServiceEnabled()
          .timeout(const Duration(seconds: 3), onTimeout: () => true);
    } catch (_) {
      serviceEnabled = true;
    }
    if (!serviceEnabled) {
      Get.snackbar(
        'Location Required',
        'GPS Location Services are turned OFF on your device. Please turn ON location services in settings to update status.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade900,
        colorText: Colors.white,
        duration: const Duration(seconds: 4),
      );
      return false;
    }

    // 2. Obtain fresh high-accuracy driver location with anti-spoofing check
    LatLng? currentPos = driverLocation.value;
    bool isMockLocationDetected = false;
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 4),
      );
      if (!kIsWeb && pos.isMocked) {
        isMockLocationDetected = true;
      } else {
        currentPos = LatLng(pos.latitude, pos.longitude);
        driverLocation.value = currentPos;
      }
    } catch (_) {
      try {
        final lastPos = await Geolocator.getLastKnownPosition()
            .timeout(const Duration(seconds: 2), onTimeout: () => null);
        if (lastPos != null) {
          if (!kIsWeb && lastPos.isMocked) {
            isMockLocationDetected = true;
          } else {
            currentPos = LatLng(lastPos.latitude, lastPos.longitude);
            driverLocation.value = currentPos;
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
      return false;
    }

    if (currentPos == null) {
      Get.snackbar(
        'GPS Signal Missing',
        'Unable to determine your current GPS location. Please ensure location permissions are granted and you have a clear sky view.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade900,
        colorText: Colors.white,
        duration: const Duration(seconds: 4),
      );
      return false;
    }

    // 3. Geofence Check for Arrived at Pickup / Cargo Loaded ('onthewaytopickup' or 'arrivedpickup' or 'intransit' from pickup)
    if (normTarget == 'onthewaytopickup' || normTarget == 'arrivedpickup' || normTarget == 'intransit') {
      final pickup = booking.pickupLocation;
      if (pickup == null || (pickup.latitude == 0 && pickup.longitude == 0)) {
        _showOutofRangeDialog(
          title: 'Location Coordinates Missing',
          message: 'Unable to verify pickup location coordinates. Please refresh your task.',
        );
        return false;
      }

      final distMeters = Geolocator.distanceBetween(
        currentPos.latitude,
        currentPos.longitude,
        pickup.latitude,
        pickup.longitude,
      );

      if (distMeters > maxPickupMeters) {
        final distKm = (distMeters / 1000).toStringAsFixed(2);
        final limitLabel = geofenceCfg.formatRadiusLabel(maxPickupMeters);
        _showOutofRangeDialog(
          title: 'Outside Pickup Geofence ($limitLabel)',
          message: 'You are currently $distKm km away from the pickup location.\n\nYou must be within $limitLabel of the pickup point to mark arrival or start trip.',
        );
        return false;
      }
    }

    // 4. Geofence Check for Complete Delivery ('delivered' or 'completed')
    if (normTarget == 'delivered' || normTarget == 'completed') {
      final dropoff = booking.dropoffLocation;
      if (dropoff == null || (dropoff.latitude == 0 && dropoff.longitude == 0)) {
        _showOutofRangeDialog(
          title: 'Location Coordinates Missing',
          message: 'Unable to verify destination location coordinates. Please refresh your task.',
        );
        return false;
      }

      final distMeters = Geolocator.distanceBetween(
        currentPos.latitude,
        currentPos.longitude,
        dropoff.latitude,
        dropoff.longitude,
      );

      if (distMeters > maxDropoffMeters) {
        final distKm = (distMeters / 1000).toStringAsFixed(2);
        final limitLabel = geofenceCfg.formatRadiusLabel(maxDropoffMeters);
        _showOutofRangeDialog(
          title: 'Outside Dropoff Geofence ($limitLabel)',
          message: 'You are currently $distKm km away from the destination.\n\nYou must be within $limitLabel of the dropoff location to complete the trip.',
        );
        return false;
      }
    }

    return true;
  }

  void _showOutofRangeDialog({
    required String title,
    required String message,
  }) {
    Get.dialog(
      AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Iconsax.location_slash, color: Colors.orange, size: 28),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
          ],
        ),
        content: Text(
          message,
          style: const TextStyle(fontSize: 13, height: 1.4, color: Colors.black87),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Get.back(),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1E293B),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Understood', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  /// Cleanly normalize status strings across all Firestore schemas
  String getNormalizedStatus(String rawStatus) {
    final clean = rawStatus.toLowerCase().trim().replaceAll(RegExp(r'[^a-z]'), '');
    if (clean.contains('deliver') || clean.contains('complete') || clean.contains('done') || clean.contains('finish')) {
      return 'delivered';
    }
    if (clean.contains('transit') || clean.contains('picked') || clean.contains('loaded') || clean.contains('started')) {
      return 'intransit';
    }
    if (clean.contains('way') || clean.contains('enroute') || clean.contains('arrived') || clean.contains('heading')) {
      return 'onthewaytopickup';
    }
    return 'confirmed';
  }

  /// Advance job status to next stage in delivery lifecycle ensuring strict sequential progression and geofence verification.
  /// Returns `true` when the transition succeeded (or queued offline), `false` if blocked or rejected by Firestore.
  Future<bool> updateJobStage(
    BookingModel booking,
    String nextStatus, {
    bool showSnackbar = true,
  }) async {
    final previousStatus = booking.status;
    final currentStatusNorm = getNormalizedStatus(previousStatus);
    final targetStatusNorm = getNormalizedStatus(nextStatus);

    debugPrint(
      '[JOB STAGE] Requested transition booking=${booking.id} '
      'from=$previousStatus ($currentStatusNorm) -> $nextStatus ($targetStatusNorm)',
    );

    // 1. Strict Sequential Transition Validation (Anti-Fraud & Security Check)
    if (currentStatusNorm == 'confirmed' && targetStatusNorm != 'onthewaytopickup') {
      if (showSnackbar) {
        Get.snackbar(
          'Security & Fraud Protection',
          'Invalid Stage Transition. You must first arrive at pickup location before starting trip or completing delivery.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.red.shade900,
          colorText: Colors.white,
          duration: const Duration(seconds: 4),
        );
      }
      return false;
    }

    if (currentStatusNorm == 'onthewaytopickup' && targetStatusNorm != 'intransit') {
      if (showSnackbar) {
        Get.snackbar(
          'Security & Fraud Protection',
          'Invalid Stage Transition. Cargo must be confirmed loaded (In Transit) before completing delivery.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.red.shade900,
          colorText: Colors.white,
          duration: const Duration(seconds: 4),
        );
      }
      return false;
    }

    if (currentStatusNorm == 'intransit' && targetStatusNorm != 'delivered') {
      if (showSnackbar) {
        Get.snackbar(
          'Security & Fraud Protection',
          'Invalid Stage Transition. Active trip in transit can only transition to Delivered.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.red.shade900,
          colorText: Colors.white,
          duration: const Duration(seconds: 4),
        );
      }
      return false;
    }

    // 2. Strict Geofence Proximity Check
    final isInRange = await verifyProximityForStageUpdate(booking, nextStatus);
    if (!isInRange) {
      debugPrint('[JOB STAGE] Blocked by proximity check for booking=${booking.id}');
      return false;
    }

    // 3. Instant optimistic UI update
    booking.status = nextStatus;
    final rawIndex = _driverBookingsRaw.indexWhere((b) => b.id == booking.id);
    if (rawIndex != -1) {
      _driverBookingsRaw[rawIndex].status = nextStatus;
    } else {
      _driverBookingsRaw.insert(0, booking);
    }

    if (nextStatus == 'delivered') {
      if (isNavigating.value) {
        isNavigating.value = false;
        try {
          flutterTts.stop();
        } catch (_) {}
      }

      // Instantly sync with DriverDashboardController
      if (Get.isRegistered<DriverDashboardController>()) {
        final dashCtrl = Get.find<DriverDashboardController>();
        dashCtrl.activeTasks.removeWhere((b) => b.id == booking.id || b.bookingId == booking.bookingId);
        dashCtrl.selectedBooking.value = null;
        dashCtrl.polylines.clear();
        dashCtrl.isNavigating.value = false;
        dashCtrl.activeTasks.refresh();
      }
    }

    _rebuildCategorizedBookings();

    try {
      final bookingRepo = Get.find<BookingRepository>();
      final authUid = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid ?? '';
      final isCompanyDriver = _storage.read('is_company_driver') == true;
      final storedCompanyId = (_storage.read('company_id') ?? '').toString().trim();
      final bookingCompanyId = (booking.companyId ?? '').trim();
      final effectiveDriverId = isCompanyDriver
          ? (bookingCompanyId.isNotEmpty
              ? bookingCompanyId
              : (storedCompanyId.isNotEmpty ? storedCompanyId : authUid))
          : authUid;

      final freshPos = driverLocation.value;
      final freshGeo = freshPos != null ? GeoPoint(freshPos.latitude, freshPos.longitude) : null;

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

      if (showSnackbar) {
        Get.snackbar(
          'Status Updated',
          nextStatus == 'delivered'
              ? 'Trip completed & delivered successfully! 🎉'
              : 'Trip status changed to ${nextStatus.toUpperCase()}',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.green,
          colorText: Colors.white,
          duration: const Duration(seconds: 3),
        );
      }
      return true;
    } on FirebaseException catch (e) {
      debugPrint('[JOB STAGE] FirebaseException (${e.code}) on booking=${booking.id}: ${e.message}');
      if (e.code == 'permission-denied' || e.code == 'failed-precondition' || e.code == 'invalid-argument') {
        // Revert optimistic update on hard server rejection
        booking.status = previousStatus;
        if (rawIndex != -1 && rawIndex < _driverBookingsRaw.length) {
          _driverBookingsRaw[rawIndex].status = previousStatus;
        }
        _rebuildCategorizedBookings();

        if (showSnackbar) {
          Get.snackbar(
            'Unable to Update Status',
            'Server rejected status update (${e.code}). Please ensure you are within geofence and try again.',
            snackPosition: SnackPosition.BOTTOM,
            backgroundColor: Colors.red.shade900,
            colorText: Colors.white,
            duration: const Duration(seconds: 4),
          );
        }
        return false;
      }

      if (showSnackbar) {
        Get.snackbar(
          'Offline Status Updated',
          'Trip status updated locally. Will sync automatically when network reconnects.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.teal.shade700,
          colorText: Colors.white,
          duration: const Duration(seconds: 3),
        );
      }
      return true;
    } catch (e) {
      debugPrint('[JOB STAGE] Exception on booking=${booking.id}: $e');
      if (showSnackbar) {
        Get.snackbar(
          'Offline Status Updated',
          'Trip status updated locally. Will sync automatically when network reconnects.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.teal.shade700,
          colorText: Colors.white,
          duration: const Duration(seconds: 3),
        );
      }
      return true;
    }
  }

  /// Audited Fleet Manager status override (inside Active Job Details only).
  /// Enforces strict sequential stage order and records `statusUpdatedBy = 'fleet_manager'`
  /// plus the mandatory reason in Firestore for dispute/compliance auditability.
  Future<bool> updateJobStageAsManagerOverride(
    BookingModel booking,
    String nextStatus, {
    required String reason,
  }) async {
    final cleanReason = reason.trim();
    if (cleanReason.length < 3) {
      Get.snackbar(
        'Reason Required',
        'Please select or enter a short reason for overriding the driver status.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.orange.shade800,
        colorText: Colors.white,
      );
      return false;
    }

    final previousStatus = booking.status;
    final currentStatusNorm = getNormalizedStatus(previousStatus);
    final targetStatusNorm = getNormalizedStatus(nextStatus);

    final bool validSequential =
        (currentStatusNorm == 'confirmed' && targetStatusNorm == 'onthewaytopickup') ||
        (currentStatusNorm == 'onthewaytopickup' && targetStatusNorm == 'intransit') ||
        (currentStatusNorm == 'intransit' && targetStatusNorm == 'delivered');

    if (!validSequential) {
      Get.snackbar(
        'Invalid Stage Order',
        'Trips must progress sequentially: Arrived at Pickup → In Transit → Delivered.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade900,
        colorText: Colors.white,
      );
      return false;
    }

    // Optimistic local state update
    booking.status = nextStatus;
    final rawIndex = _driverBookingsRaw.indexWhere((b) => b.id == booking.id);
    if (rawIndex != -1) {
      _driverBookingsRaw[rawIndex].status = nextStatus;
    }
    _rebuildCategorizedBookings();

    try {
      final bookingRepo = Get.find<BookingRepository>();
      final authUid =
          AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid ?? '';
      final truckPos = driverLocation.value;
      final truckGeo = truckPos != null ? GeoPoint(truckPos.latitude, truckPos.longitude) : null;

      if (nextStatus == 'delivered') {
        await bookingRepo
            .completeTripAndCalculateCommission(
              booking,
              authUid,
              driverLocation: truckGeo,
              statusUpdatedBy: 'fleet_manager',
              statusOverrideReason: cleanReason,
            )
            .timeout(const Duration(seconds: 15));
        if (Get.isRegistered<DriverEarningsController>()) {
          Get.find<DriverEarningsController>().fetchEarningsData();
        }
        if (Get.isRegistered<DriverDashboardController>()) {
          final dashCtrl = Get.find<DriverDashboardController>();
          dashCtrl.activeTasks
              .removeWhere((b) => b.id == booking.id || b.bookingId == booking.bookingId);
          dashCtrl.activeTasks.refresh();
        }
      } else {
        await bookingRepo
            .updateBookingStatus(
              booking.id,
              nextStatus,
              driverLocation: truckGeo,
              statusUpdatedBy: 'fleet_manager',
              statusOverrideReason: cleanReason,
            )
            .timeout(const Duration(seconds: 10));
      }

      Get.snackbar(
        'Manager Status Override Applied',
        nextStatus == 'delivered'
            ? 'Trip marked Delivered & fleet resources released. Audit note logged.'
            : 'Trip moved to ${nextStatus.toUpperCase()}. Audit note logged.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: const Color(0xFF10B981),
        colorText: Colors.white,
        duration: const Duration(seconds: 3),
      );
      return true;
    } on FirebaseException catch (e) {
      booking.status = previousStatus;
      if (rawIndex != -1 && rawIndex < _driverBookingsRaw.length) {
        _driverBookingsRaw[rawIndex].status = previousStatus;
      }
      _rebuildCategorizedBookings();
      Get.snackbar(
        'Override Failed',
        'Could not update status (${e.code}). Please verify connection and try again.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade900,
        colorText: Colors.white,
      );
      return false;
    } catch (e) {
      booking.status = previousStatus;
      if (rawIndex != -1 && rawIndex < _driverBookingsRaw.length) {
        _driverBookingsRaw[rawIndex].status = previousStatus;
      }
      _rebuildCategorizedBookings();
      Get.snackbar(
        'Override Failed',
        e.toString(),
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade900,
        colorText: Colors.white,
      );
      return false;
    }
  }

  /// Cancel/Release a confirmed trip and return it back to available freight jobs map
  Future<void> cancelTrip(BookingModel booking) async {
    final isCompanyDriver = GetStorage().read('is_company_driver') == true;
    if (isCompanyDriver) {
      AvailLoaders.showToast(
        message: 'Company drivers cannot cancel trips. Contact fleet manager.',
        icon: Iconsax.buildings,
        iconColor: Colors.amber,
        duration: const Duration(seconds: 4),
      );
      return;
    }

    try {
      AvailLoaders.showLoading('Releasing freight order...');

      final driverId = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid ?? '';
      final bookingRepo = Get.find<BookingRepository>();
      await bookingRepo.cancelTripByDriver(booking, driverId);

      // Refresh available bookings stream on driver dashboard map immediately
      if (Get.isRegistered<DriverDashboardController>()) {
        final dashCtrl = Get.find<DriverDashboardController>();
        dashCtrl.activeTasks.removeWhere((b) => b.id == booking.id);
        dashCtrl.activeTasks.refresh();
        dashCtrl.updateMarkersWithBookings();
      }

      // Stop voice navigation if active
      if (isNavigating.value) {
        isNavigating.value = false;
        try {
          flutterTts.stop();
        } catch (_) {}
      }

      // Remove from raw & active lists immediately so it never lingers in Active
      _driverBookingsRaw.removeWhere((b) => b.id == booking.id);
      _rebuildCategorizedBookings();

      AvailLoaders.hideLoading();

      // Automatically pop the detail or chat screen if open so it immediately goes back
      if (Get.context != null && Navigator.of(Get.context!).canPop()) {
        Navigator.of(Get.context!).pop();
      } else if (Get.currentRoute.contains('ActiveJobDetailScreen') || Get.currentRoute.contains('TripChatScreen')) {
        Get.back();
      }

      AvailLoaders.showToast(
        message: 'Trip Released. Returned to freight map',
        icon: Icons.info_outline_rounded,
        iconColor: Colors.amber,
      );
    } catch (e) {
      AvailLoaders.hideLoading();
      AvailLoaders.showToast(
        message: 'Could not release trip. Please try again.',
        icon: Icons.error_outline_rounded,
        iconColor: Colors.redAccent,
      );
    } finally {
      AvailLoaders.hideLoading();
    }
  }

  /// Displays an informative escalation modal for company drivers who cannot cancel trips
  void showCompanyDriverManagerContactDialog(BuildContext context, BookingModel booking) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final storage = GetStorage();
    final companyName = (storage.read('company_name') ?? booking.companyName ?? 'Fleet Company').toString();
    final companyPhone = (storage.read('company_phone') ?? '').toString();
    final truckPlate = (storage.read('company_driver_truck_plate') ?? booking.vehiclePlate ?? '').toString();
    final driverName = (storage.read('company_driver_name') ?? 'Fleet Driver').toString();

    final shortId = booking.bookingId.isNotEmpty
        ? booking.bookingId
        : (booking.id.length >= 6 ? booking.id.substring(0, 6).toUpperCase() : booking.id);

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        elevation: 8,
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Badge Icon
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark ? Colors.blue.withValues(alpha: 0.45) : Colors.blue.shade200,
                    width: 2,
                  ),
                ),
                child: const Icon(Iconsax.buildings, color: Colors.blue, size: 28),
              ),
              const SizedBox(height: 16),

              Text(
                'Trip Managed by Fleet',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : null,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),

              Text(
                'As a company driver for $companyName, you cannot cancel or unassign shipments directly. All dispatch, cancellation, and reassignment decisions are managed by your fleet operator.',
                style: TextStyle(fontSize: 12.5, color: isDark ? Colors.grey.shade300 : Colors.grey.shade700, height: 1.4),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),

              // Details Container
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Iconsax.box, size: 15, color: Colors.grey),
                        const SizedBox(width: 6),
                        Text(
                          'Trip #$shortId',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Iconsax.truck, size: 15, color: Colors.grey),
                        const SizedBox(width: 6),
                        Text(
                          truckPlate.isNotEmpty ? 'Vehicle: $truckPlate' : 'Company Fleet Truck',
                          style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade300 : Colors.grey.shade700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Iconsax.user, size: 15, color: Colors.grey),
                        const SizedBox(width: 6),
                        Text(
                          'Driver: $driverName',
                          style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade300 : Colors.grey.shade700),
                        ),
                      ],
                    ),
                    if (companyPhone.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Iconsax.call, size: 15, color: Colors.green),
                          const SizedBox(width: 6),
                          Text(
                            'Dispatch: $companyPhone',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.green),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),

              Text(
                'Experiencing a vehicle breakdown, severe delay, or emergency? Please reach out to your manager to reassign this trip to another truck.',
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.orange.shade300 : Colors.orange.shade800,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        side: BorderSide(color: isDark ? const Color(0xFF334155) : Colors.grey.shade300),
                      ),
                      child: Text(
                        'Back to Trip',
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  if (companyPhone.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          makePhoneCall(companyPhone);
                        },
                        icon: const Icon(Iconsax.call, size: 16, color: Colors.white),
                        label: const Text('Call Dispatch', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue.shade700,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Show a professional, modern confirmation modal before cancelling a trip
  void showCancelTripConfirmationDialog(BuildContext context, BookingModel booking) {
    final isCompanyDriver = GetStorage().read('is_company_driver') == true;
    if (isCompanyDriver) {
      showCompanyDriverManagerContactDialog(context, booking);
      return;
    }

    String selectedReason = 'Change of Plans / Personal Reason';
    final reasons = [
      'Vehicle Issue / Breakdown',
      'Unfavorable Traffic / Delay',
      'Incorrect Order Details',
      'Change of Plans / Personal Reason',
    ];

    final shortId = booking.bookingId.isNotEmpty
        ? booking.bookingId
        : (booking.id.length >= 6 ? booking.id.substring(0, 6).toUpperCase() : booking.id);

    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) {
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
            elevation: 8,
            backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 1. Perfectly Geometrically Centered Double-Ring Alert Badge
                    Container(
                      width: 68,
                      height: 68,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.red.withValues(alpha: 0.15) : const Color(0xFFFEF2F2),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark ? Colors.red.withValues(alpha: 0.45) : const Color(0xFFFCA5A5),
                          width: 1.5,
                        ),
                      ),
                      child: Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: Color(0xFFDC2626),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.priority_high_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 2. Title & Subtitle
                    Text(
                      'Cancel Freight Order?',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        letterSpacing: -0.3,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Releasing this order will remove it from your active trips and place it back on the map for other drivers.',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey.shade400 : Colors.grey[600],
                        height: 1.4,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),

                    // 3. Trip Summary Card
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'ORDER #$shortId',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                  color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                                ),
                              ),
                              Text(
                                AvailFormatter.formatCurrency(booking.price),
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Color(0xFF16A34A)),
                              ),
                            ],
                          ),
                          Divider(height: 14, color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                          Row(
                            children: [
                              const Icon(Iconsax.location, size: 14, color: Colors.green),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  booking.pickupAddress.isNotEmpty ? booking.pickupAddress : 'Pickup Location',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Iconsax.flag, size: 14, color: Colors.red),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  booking.dropoffAddress.isNotEmpty ? booking.dropoffAddress : 'Dropoff Location',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 4. Reason Selection Label & Structured Radio Cards
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Select Reason for Cancellation:',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.grey.shade400 : const Color(0xFF475569),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),

                    Column(
                      children: reasons.map((r) {
                        final isSelected = selectedReason == r;
                        return GestureDetector(
                          onTap: () => setState(() => selectedReason = r),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? (isDark ? Colors.red.withValues(alpha: 0.18) : const Color(0xFFFEF2F2))
                                  : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFFDC2626)
                                    : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                                width: isSelected ? 1.5 : 1.0,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                                  color: isSelected ? const Color(0xFFDC2626) : const Color(0xFF94A3B8),
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    r,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                      color: isSelected
                                          ? (isDark ? Colors.red.shade200 : const Color(0xFF991B1B))
                                          : (isDark ? Colors.grey.shade300 : const Color(0xFF334155)),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),

                    const SizedBox(height: 16),

                    // 5. Action Buttons
                    Row(
                      children: [
                        // Keep Order
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              side: BorderSide(
                                color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                                width: 1.5,
                              ),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: Text(
                              'Keep Trip',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: isDark ? Colors.white : const Color(0xFF334155),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Confirm Cancellation
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () async {
                              Navigator.pop(ctx);
                              await cancelTrip(booking);
                              if (context.mounted && Navigator.of(context).canPop()) {
                                Navigator.of(context).pop();
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFDC2626),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: const Text(
                              'Confirm Release',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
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
        },
      ),
    );
  }

  /// Modal offering choice between In-App Chat, WhatsApp, Phone Call, and SMS
  void showCommunicationOptionsModal(BuildContext context, BookingModel booking, {required bool isShipper}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final name = isShipper ? (booking.senderName.isNotEmpty ? booking.senderName : 'Shipper') : (booking.receiverName.isNotEmpty ? booking.receiverName : 'Receiver');
    final phone = isShipper ? booking.senderPhone : booking.receiverPhone;

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF334155) : Colors.grey[300],
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 15),

            Text(
              'Contact $name',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? Colors.white : Colors.black87),
            ),
            Text(phone.isNotEmpty ? phone : 'No phone provided', style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 16),

            // 1. In-App Chat (Shipper Only — active bookings only)
            if (isShipper && booking.isChatActive)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: isDark ? AvailColors.primary.withValues(alpha: 0.2) : const Color(0xFFFEF3C7),
                  child: Icon(Iconsax.message, color: isDark ? AvailColors.primary : Colors.black),
                ),
                title: const Text('In-App Trip Chat', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                subtitle: const Text('Real-time messaging inside the shipper app', style: TextStyle(fontSize: 11)),
                trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
                onTap: () {
                  Navigator.pop(ctx);
                  Get.to(() => TripChatScreen(booking: booking));
                },
              ),

            // 2. WhatsApp Option
            ListTile(
              leading: CircleAvatar(
                backgroundColor: isDark ? Colors.green.withValues(alpha: 0.2) : const Color(0xFFDCFCE7),
                child: Image.asset(
                  'assets/logos/WhatsApp_transparent_background_image.png',
                  width: 20,
                  height: 20,
                  errorBuilder: (_, __, ___) => const Icon(Icons.message_rounded, color: Color(0xFF25D366)),
                ),
              ),
              title: const Text('WhatsApp Chat', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              subtitle: const Text('Open WhatsApp application', style: TextStyle(fontSize: 11)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
              onTap: () {
                Navigator.pop(ctx);
                openWhatsApp(phone);
              },
            ),

            // 3. Direct Phone Call
            ListTile(
              leading: CircleAvatar(
                backgroundColor: isDark ? Colors.blue.withValues(alpha: 0.2) : const Color(0xFFDBEAFE),
                child: const Icon(Iconsax.call, color: Colors.blue),
              ),
              title: const Text('Direct Phone Call', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              subtitle: const Text('Call via mobile cellular network', style: TextStyle(fontSize: 11)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
              onTap: () {
                Navigator.pop(ctx);
                makePhoneCall(phone);
              },
            ),

            // 4. Send SMS
            ListTile(
              leading: CircleAvatar(
                backgroundColor: isDark ? Colors.purple.withValues(alpha: 0.2) : const Color(0xFFF3E8FF),
                child: const Icon(Iconsax.sms, color: Colors.purple),
              ),
              title: const Text('Send SMS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              subtitle: const Text('Send text message via SMS', style: TextStyle(fontSize: 11)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
              onTap: () {
                Navigator.pop(ctx);
                sendSMS(phone);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Direct Document File Download Helper
  Future<void> downloadDocumentFile(String name, String urlOrPath) async {
    if (urlOrPath.trim().isEmpty) return;

    final String cleanUrl = urlOrPath.trim();
    final bool isRemote = cleanUrl.toLowerCase().startsWith('http://') || cleanUrl.toLowerCase().startsWith('https://');

    if (isRemote) {
      try {
        Get.snackbar(
          'Downloading File',
          'Starting cloud download for $name...',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.blue,
          colorText: Colors.white,
          duration: const Duration(seconds: 2),
        );

        final Uri uri = Uri.parse(cleanUrl);
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (e) {
        Get.snackbar(
          'Download Error',
          'Unable to launch file download: $e',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.orange,
          colorText: Colors.white,
        );
      }
    } else {
      Get.snackbar(
        'Cloud Sync Required',
        'Document "$name" is stored as a local file path on the shipper device (/data/user/0/com.availprime.truck_booking/...) and was not uploaded to cloud storage. Please attach documents in the updated Shipper App to download them.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.orange,
        colorText: Colors.white,
        duration: const Duration(seconds: 5),
      );
    }
  }

  /// Modal offering choice between Download, Open With..., and In-App Preview
  void showDocumentActionModal(BuildContext context, String name, String urlOrPath, {Map<String, String>? rawDocMap}) {
    String targetUrl = urlOrPath.trim();
    if (rawDocMap != null) {
      if (rawDocMap['url'] != null && rawDocMap['url']!.toLowerCase().startsWith('http')) {
        targetUrl = rawDocMap['url']!;
      } else if (rawDocMap['downloadUrl'] != null && rawDocMap['downloadUrl']!.toLowerCase().startsWith('http')) {
        targetUrl = rawDocMap['downloadUrl']!;
      }
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF334155) : Colors.grey[300],
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 15),

            Row(
              children: [
                const Icon(Iconsax.document_text, color: Colors.blue, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    name.isNotEmpty ? name : 'Attached Document',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? Colors.white : Colors.black87),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Option 1: Download / Save File
            ListTile(
              leading: CircleAvatar(
                backgroundColor: isDark ? Colors.green.withValues(alpha: 0.2) : const Color(0xFFDCFCE7),
                child: const Icon(Iconsax.document_download, color: Colors.green),
              ),
              title: const Text('Download Document', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              subtitle: const Text('Download document file to your device', style: TextStyle(fontSize: 11)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
              onTap: () {
                Navigator.pop(ctx);
                downloadDocumentFile(name, targetUrl);
              },
            ),

            // Option 2: Open With / View
            ListTile(
              leading: CircleAvatar(
                backgroundColor: isDark ? Colors.blue.withValues(alpha: 0.2) : const Color(0xFFDBEAFE),
                child: const Icon(Iconsax.export_1, color: Colors.blue),
              ),
              title: const Text('Open With...', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              subtitle: const Text('Open in PDF reader, browser, or external viewer', style: TextStyle(fontSize: 11)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
              onTap: () {
                Navigator.pop(ctx);
                openDocument(name, targetUrl, rawDocMap: rawDocMap);
              },
            ),

            // Option 3: In-App Preview
            ListTile(
              leading: CircleAvatar(
                backgroundColor: isDark ? AvailColors.primary.withValues(alpha: 0.2) : const Color(0xFFFEF3C7),
                child: Icon(Iconsax.eye, color: isDark ? AvailColors.primary : Colors.black),
              ),
              title: const Text('Preview In-App', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              subtitle: const Text('Inspect waybill / document inside app', style: TextStyle(fontSize: 11)),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
              onTap: () {
                Navigator.pop(ctx);
                openDocument(name, targetUrl, rawDocMap: rawDocMap);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Document Opener: In-App Zoomable Image Viewer & Native PDF Viewer with Cloud Fallback
  Future<void> openDocument(String name, String urlOrPath, {Map<String, String>? rawDocMap}) async {
    // Check if rawDocMap contains a public cloud URL ('url' or 'downloadUrl')
    String targetUrl = urlOrPath.trim();
    if (rawDocMap != null) {
      if (rawDocMap['url'] != null && rawDocMap['url']!.toLowerCase().startsWith('http')) {
        targetUrl = rawDocMap['url']!;
      } else if (rawDocMap['downloadUrl'] != null && rawDocMap['downloadUrl']!.toLowerCase().startsWith('http')) {
        targetUrl = rawDocMap['downloadUrl']!;
      }
    }

    if (targetUrl.isEmpty) {
      Get.snackbar(
        'Document Missing',
        'This attached document ($name) has no valid file URL or path.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.orange,
        colorText: Colors.white,
      );
      return;
    }

    final bool isRemote = targetUrl.toLowerCase().startsWith('http://') || targetUrl.toLowerCase().startsWith('https://');
    final bool isImage = targetUrl.toLowerCase().contains('.jpg') ||
        targetUrl.toLowerCase().contains('.png') ||
        targetUrl.toLowerCase().contains('.jpeg') ||
        targetUrl.toLowerCase().contains('.webp');

    if (isImage) {
      Get.to(() => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              title: Text(name.isNotEmpty ? name : 'Document Preview', style: const TextStyle(fontSize: 14)),
              actions: [
                if (isRemote)
                  IconButton(
                    icon: const Icon(Iconsax.document_download, color: Colors.white),
                    onPressed: () => launchUrl(Uri.parse(targetUrl), mode: LaunchMode.externalApplication),
                    tooltip: 'Download / Open File',
                  ),
              ],
            ),
            body: Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: isRemote
                    ? Image.network(
                        targetUrl,
                        fit: BoxFit.contain,
                        loadingBuilder: (_, child, progress) {
                          if (progress == null) return child;
                          return const Center(child: CircularProgressIndicator(color: Colors.white));
                        },
                        errorBuilder: (_, __, ___) => const Center(
                          child: Text('Unable to load document image from cloud', style: TextStyle(color: Colors.white)),
                        ),
                      )
                    : (File(targetUrl).existsSync()
                        ? Image.file(
                            File(targetUrl),
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Center(
                              child: Text('Unable to load local document file', style: TextStyle(color: Colors.white)),
                            ),
                          )
                        : const Center(
                            child: Padding(
                              padding: EdgeInsets.all(20),
                              child: Text(
                                'This image document was saved on the shipper device cache and requires cloud sync.',
                                style: TextStyle(color: Colors.white),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )),
              ),
            ),
          ));
    } else {
      // PDF or Manifest Document
      if (isRemote) {
        final Uri uri = Uri.parse(targetUrl);
        try {
          final bool launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
          if (!launched) {
            final googleDocsUri = Uri.parse('https://docs.google.com/viewer?url=${Uri.encodeComponent(targetUrl)}');
            await launchUrl(googleDocsUri, mode: LaunchMode.externalApplication);
          }
        } catch (_) {
          final googleDocsUri = Uri.parse('https://docs.google.com/viewer?url=${Uri.encodeComponent(targetUrl)}');
          try {
            await launchUrl(googleDocsUri, mode: LaunchMode.externalApplication);
          } catch (e2) {
            Get.snackbar(
              'Document Viewer',
              'Please ensure a PDF viewer or web browser is installed.',
              snackPosition: SnackPosition.BOTTOM,
              backgroundColor: Colors.orange,
              colorText: Colors.white,
            );
          }
        }
      } else {
        // Local file path
        final bool fileExists = File(targetUrl).existsSync();
        if (fileExists) {
          try {
            final Uri uri = Uri.file(targetUrl);
            await launchUrl(uri, mode: LaunchMode.externalNonBrowserApplication);
          } catch (_) {
            Get.snackbar(
              'Document Security',
              'Android prevents opening raw private sandbox paths ($name) across different app processes.',
              snackPosition: SnackPosition.BOTTOM,
              backgroundColor: Colors.orange,
              colorText: Colors.white,
            );
          }
        } else {
          Get.snackbar(
            'Unsynced Local Document',
            'Document "$name" was attached as a local path on the shipper device (/data/user/0/com.availprime.truck_booking). To view it on other devices, open the booking in the Shipper App to trigger cloud sync.',
            snackPosition: SnackPosition.BOTTOM,
            backgroundColor: Colors.orange,
            colorText: Colors.white,
            duration: const Duration(seconds: 5),
          );
        }
      }
    }
  }

  /// Launch External Turn-by-Turn GPS Navigation (Google Maps / Waze)
  Future<void> openExternalTurnByTurnNavigation(LatLng destination) async {
    DriverPreferencesService.instance.triggerHaptic();
    final preferred = DriverPreferencesService.instance.preferredMapNav.value;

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

  Future<void> makePhoneCall(String phoneNumber) async {
    if (phoneNumber.isEmpty) return;
    final Uri launchUri = Uri(scheme: 'tel', path: phoneNumber);
    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    }
  }

  Future<void> openWhatsApp(String phoneNumber) async {
    if (phoneNumber.trim().isEmpty) {
      Get.snackbar('WhatsApp', 'No phone number provided for WhatsApp contact.',
          snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.orange, colorText: Colors.white);
      return;
    }

    String cleanPhone = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');

    // Normalize local phone number (e.g. 0241234567 -> 233241234567)
    if (cleanPhone.startsWith('0') && cleanPhone.length == 10) {
      cleanPhone = '233${cleanPhone.substring(1)}';
    } else if (cleanPhone.startsWith('+')) {
      cleanPhone = cleanPhone.substring(1);
    }

    final Uri whatsappAppUri = Uri.parse('whatsapp://send?phone=$cleanPhone');
    final Uri whatsappWebUri = Uri.parse('https://wa.me/$cleanPhone');

    try {
      final bool launched = await launchUrl(whatsappAppUri, mode: LaunchMode.externalApplication);
      if (!launched) {
        await launchUrl(whatsappWebUri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      try {
        await launchUrl(whatsappWebUri, mode: LaunchMode.externalApplication);
      } catch (e) {
        if (kDebugMode) {
          print('WhatsApp Launch Error: $e');
        }
        Get.snackbar(
          'WhatsApp Error',
          'Could not open WhatsApp for $phoneNumber. Please ensure WhatsApp is installed on your device.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.orange,
          colorText: Colors.white,
          duration: const Duration(seconds: 3),
        );
      }
    }
  }

  Future<void> sendSMS(String phoneNumber) async {
    if (phoneNumber.trim().isEmpty) {
      Get.snackbar('SMS', 'No phone number provided for SMS.',
          snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.orange, colorText: Colors.white);
      return;
    }

    final cleanPhone = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
    final Uri smsUri = Uri.parse('sms:$cleanPhone');
    final Uri smstoUri = Uri.parse('smsto:$cleanPhone');

    try {
      final bool launched = await launchUrl(smsUri, mode: LaunchMode.externalApplication);
      if (!launched) {
        await launchUrl(smstoUri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      try {
        await launchUrl(smstoUri, mode: LaunchMode.externalApplication);
      } catch (e) {
        if (kDebugMode) {
          print('SMS Launch Error: $e');
        }
        Get.snackbar('SMS Error', 'Could not open SMS application for $phoneNumber',
            snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.orange, colorText: Colors.white);
      }
    }
  }
}
