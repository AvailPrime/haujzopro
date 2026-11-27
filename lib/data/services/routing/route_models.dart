import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class RouteStepSegment {
  final List<LatLng> points;
  final Color color;
  final int delaySeconds;

  RouteStepSegment({
    required this.points,
    required this.color,
    required this.delaySeconds,
  });
}

class NavigationStep {
  final String instruction;
  final String rawManeuver;
  final IconData icon;
  final int distanceMeters;
  final String distanceText;
  final int durationSeconds;
  final LatLng startLocation;
  final LatLng endLocation;
  final List<LatLng> stepPoints;

  NavigationStep({
    required this.instruction,
    required this.rawManeuver,
    required this.icon,
    required this.distanceMeters,
    required this.distanceText,
    required this.durationSeconds,
    required this.startLocation,
    required this.endLocation,
    required this.stepPoints,
  });
}

class RealRouteResult {
  final List<LatLng> points;
  final List<RouteStepSegment> stepSegments;
  final List<NavigationStep> navSteps;
  final LatLng midpoint;
  final String distanceText;
  final String durationText;
  final String durationInTrafficText;
  final int trafficDelaySeconds;
  final String routeSummary;
  final String trafficStatus;
  final Color trafficColor;

  RealRouteResult({
    required this.points,
    required this.stepSegments,
    this.navSteps = const [],
    required this.midpoint,
    required this.distanceText,
    required this.durationText,
    required this.durationInTrafficText,
    required this.trafficDelaySeconds,
    required this.routeSummary,
    required this.trafficStatus,
    required this.trafficColor,
  });
}
