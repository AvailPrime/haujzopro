import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:iconsax/iconsax.dart';

import 'directions_stub_helper.dart'
    if (dart.library.js_interop) 'directions_web_helper.dart';
import 'route_models.dart';

class WebRoadRoutingHelper {
  WebRoadRoutingHelper._();

  /// Formats total minutes cleanly into `"Xh Ym"` when >= 60 mins, or `"X mins"`.
  static String formatDuration(int totalMinutes) {
    final safeMins = totalMinutes.clamp(1, 100000);
    if (safeMins >= 60) {
      final hours = safeMins ~/ 60;
      final mins = safeMins % 60;
      return mins > 0 ? '${hours}h ${mins}m' : '${hours}h';
    }
    return '$safeMins mins';
  }

  /// Formats a duration string for compact map callout pills (e.g. `"351 mins"` -> `"5h 51m"`, `"24 mins"` -> `"24m"`).
  static String formatCalloutTime(String rawTimeText) {
    var cleaned = rawTimeText
        .replaceAll(RegExp(r'\s*\(.*?\)'), '')
        .replaceAll('hours', 'h')
        .replaceAll('hour', 'h')
        .trim();

    // If raw text is e.g. "351 mins" or "351 min", convert >= 60 mins to "5h 51m"
    final minsOnlyMatch =
        RegExp(r'^(\d+)\s*mins?$', caseSensitive: false).firstMatch(cleaned);
    if (minsOnlyMatch != null) {
      final totalMins = int.tryParse(minsOnlyMatch.group(1) ?? '');
      if (totalMins != null) {
        if (totalMins >= 60) {
          final h = totalMins ~/ 60;
          final m = totalMins % 60;
          return m > 0 ? '${h}h ${m}m' : '${h}h';
        }
        return '${totalMins}m';
      }
    }

    cleaned = cleaned
        .replaceAll(RegExp(r'\s+mins?\b', caseSensitive: false), 'm')
        .replaceAll(RegExp(r'\s+hrs?\b', caseSensitive: false), 'h')
        .replaceAll(RegExp(r'\s+h\b', caseSensitive: false), 'h')
        .trim();

    if (cleaned.length > 9) {
      cleaned = cleaned.substring(0, 9).trim();
    }
    return cleaned.isEmpty ? 'Route' : cleaned;
  }

  /// Cache key including sequential intermediate waypoints (~11m precision).
  static String buildCacheKey(
    LatLng origin,
    LatLng destination, [
    List<LatLng> waypoints = const [],
  ]) {
    final sb = StringBuffer();
    sb.write(
      '${origin.latitude.toStringAsFixed(4)},${origin.longitude.toStringAsFixed(4)}',
    );
    for (final wp in waypoints) {
      sb.write(
        '_${wp.latitude.toStringAsFixed(4)},${wp.longitude.toStringAsFixed(4)}',
      );
    }
    sb.write(
      '_${destination.latitude.toStringAsFixed(4)},${destination.longitude.toStringAsFixed(4)}',
    );
    return sb.toString();
  }

  static LatLng _projectPointOntoSegment(LatLng p, LatLng a, LatLng b) {
    final double ax = a.longitude;
    final double ay = a.latitude;
    final double bx = b.longitude;
    final double by = b.latitude;
    final double px = p.longitude;
    final double py = p.latitude;

    final double dx = bx - ax;
    final double dy = by - ay;
    if (dx == 0 && dy == 0) return a;

    final double t = ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy);
    final double clampedT = t.clamp(0.0, 1.0);
    return LatLng(ay + clampedT * dy, ax + clampedT * dx);
  }

  /// Verifies that a route polyline passes within [thresholdMeters] of every intermediate waypoint
  /// using point-to-segment projection (so long straight highway segments do not falsely fail).
  static bool routeTraversesAllWaypoints(
    List<LatLng> points,
    List<LatLng> waypoints, {
    double thresholdMeters = 1500.0,
  }) {
    if (waypoints.isEmpty) return true;
    if (points.length < 2) return false;

    int searchStartIndex = 0;
    for (final wp in waypoints) {
      bool passedNear = false;
      int bestSegIdx = searchStartIndex;

      for (int i = searchStartIndex; i < points.length - 1; i++) {
        final proj = _projectPointOntoSegment(wp, points[i], points[i + 1]);
        final dist = Geolocator.distanceBetween(
          wp.latitude,
          wp.longitude,
          proj.latitude,
          proj.longitude,
        );
        if (dist <= thresholdMeters) {
          passedNear = true;
          searchStartIndex = i;
          break;
        }
      }

      if (!passedNear) {
        for (int i = 0; i < searchStartIndex && i < points.length - 1; i++) {
          final proj = _projectPointOntoSegment(wp, points[i], points[i + 1]);
          final dist = Geolocator.distanceBetween(
            wp.latitude,
            wp.longitude,
            proj.latitude,
            proj.longitude,
          );
          if (dist <= thresholdMeters) {
            passedNear = true;
            bestSegIdx = i;
            break;
          }
        }
        if (!passedNear) return false;
        searchStartIndex = bestSegIdx;
      }
    }
    return true;
  }

  /// Ensures road polyline endpoints remain strictly on the drivable road network,
  /// avoiding artificial lines across buildings or yards.
  static void snapEndpoints(
    List<LatLng> routePoints,
    LatLng origin,
    LatLng destination, [
    List<RouteStepSegment>? segments,
    double maxSnapMeters = 3.0,
  ]) {
    if (routePoints.isEmpty) return;

    final double distToOrigin = Geolocator.distanceBetween(
      origin.latitude,
      origin.longitude,
      routePoints.first.latitude,
      routePoints.first.longitude,
    );
    if (distToOrigin <= maxSnapMeters && distToOrigin > 0.1) {
      routePoints[0] = origin;
      if (segments != null &&
          segments.isNotEmpty &&
          segments.first.points.isNotEmpty) {
        segments.first.points[0] = origin;
      }
    }

    final double distToDest = Geolocator.distanceBetween(
      destination.latitude,
      destination.longitude,
      routePoints.last.latitude,
      routePoints.last.longitude,
    );
    if (distToDest <= maxSnapMeters && distToDest > 0.1) {
      routePoints[routePoints.length - 1] = destination;
      if (segments != null &&
          segments.isNotEmpty &&
          segments.last.points.isNotEmpty) {
        segments.last.points[segments.last.points.length - 1] = destination;
      }
    }
  }

  /// Generates smooth multi-stop curved fallback waypoints visiting [origin, ...waypoints, destination].
  static List<LatLng> generateMultiStopCurvedWaypoints(
    LatLng origin,
    LatLng destination, [
    List<LatLng> waypoints = const [],
  ]) {
    final anchors = <LatLng>[origin, ...waypoints, destination];
    final List<LatLng> fullPoints = [];

    for (int segIdx = 0; segIdx < anchors.length - 1; segIdx++) {
      final start = anchors[segIdx];
      final end = anchors[segIdx + 1];

      final double midLat = (start.latitude + end.latitude) / 2;
      final double midLng = (start.longitude + end.longitude) / 2;
      final double dLat = end.latitude - start.latitude;
      final double dLng = end.longitude - start.longitude;
      final double offsetLat = -dLng * 0.14;
      final double offsetLng = dLat * 0.14;
      final LatLng controlPoint =
          LatLng(midLat + offsetLat, midLng + offsetLng);

      const int steps = 16;
      for (int i = 0; i <= steps; i++) {
        if (segIdx > 0 && i == 0) continue;
        final double t = i / steps;
        final double lat = (1 - t) * (1 - t) * start.latitude +
            2 * (1 - t) * t * controlPoint.latitude +
            t * t * end.latitude;
        final double lng = (1 - t) * (1 - t) * start.longitude +
            2 * (1 - t) * t * controlPoint.longitude +
            t * t * end.longitude;
        fullPoints.add(LatLng(lat, lng));
      }
    }

    return fullPoints;
  }

  /// Offline fallback [RealRouteResult] visiting all stops sequentially.
  static List<RealRouteResult> buildOfflineCurvedRealRoutes({
    required LatLng origin,
    required LatLng destination,
    List<LatLng> waypoints = const [],
  }) {
    final offlinePoints =
        generateMultiStopCurvedWaypoints(origin, destination, waypoints);
    final List<NavigationStep> offlineSteps = [];

    for (int i = 0; i < offlinePoints.length - 1; i += 4) {
      final p1 = offlinePoints[i];
      final p2 = offlinePoints[(i + 4).clamp(0, offlinePoints.length - 1)];
      final distM = Geolocator.distanceBetween(
        p1.latitude,
        p1.longitude,
        p2.latitude,
        p2.longitude,
      ).round();
      final bearing = Geolocator.bearingBetween(
        p1.latitude,
        p1.longitude,
        p2.latitude,
        p2.longitude,
      );

      String dirName = 'Proceed straight';
      IconData icon = Iconsax.arrow_up_3;
      if (bearing > 45 && bearing <= 135) {
        dirName = 'Turn right ahead';
        icon = Iconsax.arrow_right_1;
      } else if (bearing < -45 && bearing >= -135) {
        dirName = 'Turn left ahead';
        icon = Iconsax.arrow_left_1;
      }

      offlineSteps.add(
        NavigationStep(
          instruction: '$dirName toward destination',
          rawManeuver: 'straight',
          icon: icon,
          distanceMeters: distM,
          distanceText: distM >= 1000
              ? '${(distM / 1000).toStringAsFixed(1)} km'
              : '$distM m',
          durationSeconds: (distM / 10).round(),
          startLocation: p1,
          endLocation: p2,
          stepPoints: offlinePoints.sublist(
            i,
            (i + 5).clamp(0, offlinePoints.length),
          ),
        ),
      );
    }

    double totalDistMeters = 0;
    for (int i = 0; i < offlinePoints.length - 1; i++) {
      totalDistMeters += Geolocator.distanceBetween(
        offlinePoints[i].latitude,
        offlinePoints[i].longitude,
        offlinePoints[i + 1].latitude,
        offlinePoints[i + 1].longitude,
      );
    }

    final double distKm = totalDistMeters / 1000.0;
    final String distText = totalDistMeters >= 1000
        ? '${distKm.toStringAsFixed(1)} km'
        : '${totalDistMeters.round()} m';
    final int estMinutes = (distKm / 42.0 * 60).round().clamp(5, 1440);
    final String durText = formatDuration(estMinutes);

    return [
      RealRouteResult(
        points: offlinePoints,
        stepSegments: [
          RouteStepSegment(
            points: offlinePoints,
            color: const Color(0xFF10B981),
            delaySeconds: 0,
          ),
        ],
        navSteps: offlineSteps,
        midpoint: offlinePoints.isNotEmpty
            ? offlinePoints[offlinePoints.length ~/ 2]
            : destination,
        distanceText: distText,
        durationText: durText,
        durationInTrafficText: durText,
        trafficDelaySeconds: 0,
        routeSummary: 'Offline Road Curve',
        trafficStatus: 'Offline Navigation Active',
        trafficColor: const Color(0xFF0088FF),
      ),
    ];
  }

  /// Queries Google Maps JS `google.maps.DirectionsService` (browser-safe, no CORS)
  /// and converts the response into [RealRouteResult] entries.
  static Future<List<RealRouteResult>> fetchWebJsRealRoutes({
    required LatLng origin,
    required LatLng destination,
    List<LatLng> waypoints = const [],
  }) async {
    try {
      final data = await fetchGoogleDirectionsViaWebJs(
        origin: origin,
        destination: destination,
        waypoints: waypoints,
      );
      if (data == null || data['routes'] == null) return [];

      final rawRoutes = (data['routes'] as List?) ?? [];
      if (rawRoutes.isEmpty) return [];

      final List<RealRouteResult> results = [];

      for (final rawRoute in rawRoutes) {
        final routeMap = Map<String, dynamic>.from(rawRoute as Map);
        final summary = routeMap['summary'] as String? ?? '';
        final legsRaw = (routeMap['legs'] as List?) ?? [];

        int totalDistanceMeters = 0;
        int totalNormalDurationSeconds = 0;
        int totalTrafficDurationSeconds = 0;
        int totalDelaySeconds = 0;

        final List<RouteStepSegment> segments = [];
        final List<LatLng> fullDetailedPoints = [];
        final List<NavigationStep> navSteps = [];

        for (final rawLeg in legsRaw) {
          final leg = Map<String, dynamic>.from(rawLeg as Map);
          final distVal = (leg['distanceValue'] as num?)?.round() ?? 0;
          final durVal = (leg['durationValue'] as num?)?.toInt() ?? 0;
          final durTrafficVal =
              (leg['durationInTrafficValue'] as num?)?.toInt() ?? durVal;

          totalDistanceMeters += distVal;
          totalNormalDurationSeconds += durVal;
          totalTrafficDurationSeconds += durTrafficVal;
          final legDelay = (durTrafficVal - durVal).clamp(0, 7200);
          totalDelaySeconds += legDelay;

          final rawSteps = (leg['steps'] as List?) ?? [];
          for (final rawStep in rawSteps) {
            final s = Map<String, dynamic>.from(rawStep as Map);
            final rawHtml = s['instruction'] as String? ?? '';
            final cleanText = cleanHtmlInstruction(rawHtml);
            final rawManeuver = s['maneuver'] as String? ?? '';
            final stepDistVal = (s['distanceValue'] as num?)?.round() ?? 0;
            final stepDistTxt = s['distanceText'] as String? ?? '';
            final stepDurVal = (s['durationValue'] as num?)?.toInt() ?? 1;

            final startLat = (s['startLat'] as num?)?.toDouble() ?? 0.0;
            final startLng = (s['startLng'] as num?)?.toDouble() ?? 0.0;
            final endLat = (s['endLat'] as num?)?.toDouble() ?? 0.0;
            final endLng = (s['endLng'] as num?)?.toDouble() ?? 0.0;

            final rawPath = (s['path'] as List?) ?? [];
            final List<LatLng> stepPoints = rawPath.map((pt) {
              final pair = pt as List;
              return LatLng(
                (pair[0] as num).toDouble(),
                (pair[1] as num).toDouble(),
              );
            }).toList();

            if (cleanText.isNotEmpty) {
              navSteps.add(
                NavigationStep(
                  instruction: cleanText,
                  rawManeuver: rawManeuver,
                  icon: getManeuverIcon(rawManeuver, rawHtml),
                  distanceMeters: stepDistVal,
                  distanceText: stepDistTxt.isNotEmpty
                      ? stepDistTxt
                      : '${(stepDistVal / 1000).toStringAsFixed(1)} km',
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
                    (fullDetailedPoints.last.latitude - pt.latitude).abs() >
                        0.000001 ||
                    (fullDetailedPoints.last.longitude - pt.longitude).abs() >
                        0.000001) {
                  fullDetailedPoints.add(pt);
                }
              }

              final double speedKmh =
                  (stepDistVal / (stepDurVal > 0 ? stepDurVal : 1)) * 3.6;
              Color segmentColor;
              if (speedKmh < 18 && stepDistVal > 60 && legDelay > 120) {
                segmentColor = const Color(0xFFEF4444);
              } else if (speedKmh < 30 && stepDistVal > 60 && legDelay > 60) {
                segmentColor = const Color(0xFFF5AB02);
              } else {
                segmentColor = const Color(0xFF10B981);
              }

              segments.add(
                RouteStepSegment(
                  points: stepPoints,
                  color: segmentColor,
                  delaySeconds: 0,
                ),
              );
            }
          }
        }

        final List<LatLng> overviewPoints = [];
        final rawOverview = (routeMap['overviewPath'] as List?) ?? [];
        for (final pt in rawOverview) {
          final pair = pt as List;
          overviewPoints.add(
            LatLng((pair[0] as num).toDouble(), (pair[1] as num).toDouble()),
          );
        }

        final List<LatLng> routePoints = fullDetailedPoints.isNotEmpty
            ? fullDetailedPoints
            : overviewPoints;

        if (routePoints.isEmpty) continue;
        if (waypoints.isNotEmpty &&
            !routeTraversesAllWaypoints(routePoints, waypoints)) {
          continue;
        }

        snapEndpoints(routePoints, origin, destination, segments);

        if (segments.isEmpty && routePoints.length >= 2) {
          segments.add(
            RouteStepSegment(
              points: routePoints,
              color: const Color(0xFF10B981),
              delaySeconds: totalDelaySeconds,
            ),
          );
        }

        final LatLng midpoint = routePoints[routePoints.length ~/ 2];
        final double distKm = totalDistanceMeters / 1000.0;
        final String distText = '${distKm.toStringAsFixed(1)} km';
        final int normalMins = (totalNormalDurationSeconds / 60).round();
        final int trafficMins = (totalTrafficDurationSeconds / 60).round();

        final String durTrafficText = formatDuration(trafficMins);
        final String durText = formatDuration(normalMins);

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

      return results;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Web JS Directions notice: $e');
      }
      return [];
    }
  }

  /// Queries OSRM Driving Road Network API (CORS-friendly for Web, supports multi-stop waypoints)
  /// as a real-road fallback if Google Directions is unavailable.
  static Future<List<RealRouteResult>> fetchOsrmRealRoutes({
    required LatLng origin,
    required LatLng destination,
    List<LatLng> waypoints = const [],
  }) async {
    try {
      final coordBuf = StringBuffer();
      coordBuf.write('${origin.longitude},${origin.latitude};');
      for (final wp in waypoints) {
        coordBuf.write('${wp.longitude},${wp.latitude};');
      }
      coordBuf.write('${destination.longitude},${destination.latitude}');

      final baseUri =
          'https://router.project-osrm.org/route/v1/driving/$coordBuf';
      final url = waypoints.isEmpty
          ? '$baseUri?overview=full&geometries=geojson&steps=true&alternatives=true'
          : '$baseUri?overview=full&geometries=geojson&steps=true';

      final response = await http
          .get(Uri.parse(url), headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) return [];

      final data = json.decode(response.body);
      if (data['code'] != 'Ok' ||
          data['routes'] == null ||
          (data['routes'] as List).isEmpty) {
        return [];
      }

      final List<RealRouteResult> results = [];

      for (final rawRoute in (data['routes'] as List)) {
        final route = Map<String, dynamic>.from(rawRoute as Map);
        final geometry = route['geometry'];
        final rawCoords = (geometry?['coordinates'] as List?) ?? [];

        final List<LatLng> overviewPoints = rawCoords.map((c) {
          final lng = (c[0] as num).toDouble();
          final lat = (c[1] as num).toDouble();
          return LatLng(lat, lng);
        }).toList();

        final List<LatLng> fullPoints = [];
        final List<RouteStepSegment> segments = [];
        final List<NavigationStep> navSteps = [];
        final legs = (route['legs'] as List?) ?? [];

        for (int legIdx = 0; legIdx < legs.length; legIdx++) {
          final leg = Map<String, dynamic>.from(legs[legIdx] as Map);
          final legSteps = (leg['steps'] as List?) ?? [];

          for (final rawStep in legSteps) {
            final s = Map<String, dynamic>.from(rawStep as Map);
            final maneuverObj =
                Map<String, dynamic>.from((s['maneuver'] as Map?) ?? {});
            final maneuverType = maneuverObj['type'] as String? ?? 'straight';
            final maneuverModifier = maneuverObj['modifier'] as String? ?? '';
            final streetName = (s['name'] as String?)?.trim();
            final nameDisplay = (streetName != null && streetName.isNotEmpty)
                ? streetName
                : 'Freight Road';

            String instruction = 'Continue on $nameDisplay';
            if (maneuverType == 'depart') {
              instruction = 'Depart towards $nameDisplay';
            } else if (maneuverType == 'arrive') {
              instruction = legIdx < legs.length - 1
                  ? 'Arrive at Stop ${legIdx + 1}'
                  : 'Arrive at destination';
            } else if (maneuverType == 'turn') {
              instruction = 'Turn $maneuverModifier onto $nameDisplay';
            } else if (maneuverType == 'roundabout') {
              instruction =
                  'Enter roundabout and take exit onto $nameDisplay';
            } else if (maneuverType == 'fork') {
              instruction = 'Keep $maneuverModifier at fork onto $nameDisplay';
            }

            final stepDistM = ((s['distance'] as num?)?.toDouble() ?? 0.0).round();
            final stepDurS = ((s['duration'] as num?)?.toDouble() ?? 1.0).round();
            final stepCoords = (s['geometry']?['coordinates'] as List?) ?? [];

            final List<LatLng> stepPoints = stepCoords.map((c) {
              return LatLng(
                (c[1] as num).toDouble(),
                (c[0] as num).toDouble(),
              );
            }).toList();

            if (stepPoints.isNotEmpty) {
              final rawManeuver = maneuverType == 'turn'
                  ? 'turn-$maneuverModifier'
                  : maneuverType;

              navSteps.add(
                NavigationStep(
                  instruction: instruction,
                  rawManeuver: rawManeuver,
                  icon: getManeuverIcon(rawManeuver, instruction),
                  distanceMeters: stepDistM,
                  distanceText: stepDistM >= 1000
                      ? '${(stepDistM / 1000).toStringAsFixed(1)} km'
                      : '$stepDistM m',
                  durationSeconds: stepDurS,
                  startLocation: stepPoints.first,
                  endLocation: stepPoints.last,
                  stepPoints: stepPoints,
                ),
              );

              for (final pt in stepPoints) {
                if (fullPoints.isEmpty ||
                    (fullPoints.last.latitude - pt.latitude).abs() >
                        0.000001 ||
                    (fullPoints.last.longitude - pt.longitude).abs() >
                        0.000001) {
                  fullPoints.add(pt);
                }
              }

              if (stepPoints.length >= 2) {
                segments.add(
                  RouteStepSegment(
                    points: stepPoints,
                    color: const Color(0xFF10B981),
                    delaySeconds: 0,
                  ),
                );
              }
            }
          }
        }

        final routePoints =
            fullPoints.isNotEmpty ? fullPoints : overviewPoints;
        if (routePoints.isEmpty) continue;
        if (waypoints.isNotEmpty &&
            !routeTraversesAllWaypoints(routePoints, waypoints)) {
          continue;
        }

        snapEndpoints(routePoints, origin, destination, segments);

        if (segments.isEmpty && routePoints.length >= 2) {
          segments.add(
            RouteStepSegment(
              points: routePoints,
              color: const Color(0xFF10B981),
              delaySeconds: 0,
            ),
          );
        }

        final distMeters = (route['distance'] as num?)?.toDouble() ?? 0.0;
        final durSeconds = (route['duration'] as num?)?.toDouble() ?? 0.0;
        final distKm = distMeters / 1000.0;
        final mins = ((durSeconds * 1.25) / 60).round().clamp(1, 100000);
        final durText = formatDuration(mins);

        final summaryParts = legs
            .map((l) => l['summary']?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .toSet()
            .join(' → ');

        results.add(
          RealRouteResult(
            points: routePoints,
            stepSegments: segments,
            navSteps: navSteps,
            midpoint: routePoints[routePoints.length ~/ 2],
            distanceText: '${distKm.toStringAsFixed(1)} km',
            durationText: durText,
            durationInTrafficText: durText,
            trafficDelaySeconds: 0,
            routeSummary:
                summaryParts.isNotEmpty ? 'via $summaryParts' : 'Road Route',
            trafficStatus: 'Smooth Traffic Flow',
            trafficColor: const Color(0xFF10B981),
          ),
        );
      }

      return results;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('OSRM route fetch notice: $e');
      }
      return [];
    }
  }

  /// Fast polyline point fetcher for Web (Google JS SDK -> OSRM) or OSRM fallback on any platform.
  static Future<List<LatLng>> fetchRoadPolylinePoints({
    required LatLng origin,
    required LatLng destination,
    List<LatLng> waypoints = const [],
  }) async {
    if (kIsWeb) {
      final webRoutes = await fetchWebJsRealRoutes(
        origin: origin,
        destination: destination,
        waypoints: waypoints,
      );
      if (webRoutes.isNotEmpty && webRoutes.first.points.length >= 2) {
        return webRoutes.first.points;
      }
    }

    final osrmRoutes = await fetchOsrmRealRoutes(
      origin: origin,
      destination: destination,
      waypoints: waypoints,
    );
    if (osrmRoutes.isNotEmpty && osrmRoutes.first.points.length >= 2) {
      return osrmRoutes.first.points;
    }

    return [];
  }

  static String cleanHtmlInstruction(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static IconData getManeuverIcon(String maneuver, String htmlText) {
    final m = maneuver.toLowerCase();
    final txt = htmlText.toLowerCase();

    if (m.contains('right') || txt.contains('turn right')) {
      if (m.contains('slight') || txt.contains('slight right')) {
        return Iconsax.arrow_right_3;
      }
      return Iconsax.arrow_right_1;
    }
    if (m.contains('left') || txt.contains('turn left')) {
      if (m.contains('slight') || txt.contains('slight left')) {
        return Iconsax.arrow_left_2;
      }
      return Iconsax.arrow_left_1;
    }
    if (m.contains('roundabout') || txt.contains('roundabout')) {
      return Iconsax.refresh;
    }
    if (m.contains('uturn') || txt.contains('u-turn')) {
      return Iconsax.rotate_left;
    }
    if (m.contains('keep-left') ||
        txt.contains('keep left') ||
        txt.contains('fork left')) {
      return Iconsax.arrow_left_3;
    }
    if (m.contains('keep-right') ||
        txt.contains('keep right') ||
        txt.contains('fork right')) {
      return Iconsax.arrow_right_3;
    }
    if (txt.contains('merge') || m.contains('merge')) {
      return Iconsax.import;
    }
    return Iconsax.arrow_up_3;
  }
}
