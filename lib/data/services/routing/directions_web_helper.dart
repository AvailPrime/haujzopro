import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Queries Google Maps JS SDK `google.maps.DirectionsService` directly in the browser.
/// This avoids REST API CORS errors on Flutter Web while supporting multi-stop waypoints,
/// alternative routes, and traffic-aware durations.
Future<Map<String, dynamic>?> fetchGoogleDirectionsViaWebJs({
  required LatLng origin,
  required LatLng destination,
  List<LatLng> waypoints = const [],
}) async {
  try {
    final googleObj = globalContext.getProperty('google'.toJS);
    if (googleObj.isUndefinedOrNull) return null;

    final mapsObj = (googleObj as JSObject).getProperty('maps'.toJS);
    if (mapsObj.isUndefinedOrNull) return null;

    final directionsServiceCtor =
        (mapsObj as JSObject).getProperty('DirectionsService'.toJS);
    if (directionsServiceCtor.isUndefinedOrNull) return null;

    final service =
        (directionsServiceCtor as JSFunction).callAsConstructor<JSObject>();

    final request = JSObject();
    request.setProperty(
      'origin'.toJS,
      _latLngLiteral(origin.latitude, origin.longitude),
    );
    request.setProperty(
      'destination'.toJS,
      _latLngLiteral(destination.latitude, destination.longitude),
    );
    request.setProperty('travelMode'.toJS, 'DRIVING'.toJS);
    request.setProperty('provideRouteAlternatives'.toJS, true.toJS);

    if (waypoints.isNotEmpty) {
      final wpList = <JSObject>[];
      for (final wp in waypoints) {
        final wpObj = JSObject();
        wpObj.setProperty(
          'location'.toJS,
          _latLngLiteral(wp.latitude, wp.longitude),
        );
        wpObj.setProperty('stopover'.toJS, true.toJS);
        wpList.add(wpObj);
      }
      request.setProperty('waypoints'.toJS, wpList.toJS);
      request.setProperty('optimizeWaypoints'.toJS, false.toJS);
    }

    final drivingOptions = JSObject();
    drivingOptions.setProperty(
      'departureTime'.toJS,
      globalContext.callMethod<JSAny>('eval'.toJS, 'new Date()'.toJS),
    );
    drivingOptions.setProperty('trafficModel'.toJS, 'bestguess'.toJS);
    request.setProperty('drivingOptions'.toJS, drivingOptions);

    final completer = Completer<Map<String, dynamic>?>();

    void onResult(JSAny? result, JSAny? status) {
      if (completer.isCompleted) return;
      try {
        final statusStr = (status as JSString?)?.toDart ?? '';
        if (statusStr != 'OK' || result.isUndefinedOrNull) {
          completer.complete(null);
          return;
        }

        final resObj = result as JSObject;
        final rawRoutes = resObj.getProperty('routes'.toJS);
        if (rawRoutes.isUndefinedOrNull) {
          completer.complete(null);
          return;
        }

        final routesArray = (rawRoutes as JSArray<JSObject>).toDart;
        final List<Map<String, dynamic>> parsedRoutes = [];

        for (final routeObj in routesArray) {
          final summary =
              (routeObj.getProperty('summary'.toJS) as JSString?)?.toDart ?? '';
          final legsProp = routeObj.getProperty('legs'.toJS);
          final legsArray = legsProp.isUndefinedOrNull
              ? <JSObject>[]
              : (legsProp as JSArray<JSObject>).toDart;

          final List<Map<String, dynamic>> parsedLegs = [];
          for (final legObj in legsArray) {
            final distObj = legObj.getProperty('distance'.toJS) as JSObject?;
            final durObj = legObj.getProperty('duration'.toJS) as JSObject?;
            final durTrafficObj =
                legObj.getProperty('duration_in_traffic'.toJS) as JSObject?;

            final stepsProp = legObj.getProperty('steps'.toJS);
            final stepsArray = stepsProp.isUndefinedOrNull
                ? <JSObject>[]
                : (stepsProp as JSArray<JSObject>).toDart;

            final List<Map<String, dynamic>> parsedSteps = [];
            for (final stepObj in stepsArray) {
              final stepDistObj =
                  stepObj.getProperty('distance'.toJS) as JSObject?;
              final stepDurObj =
                  stepObj.getProperty('duration'.toJS) as JSObject?;
              final startLocObj =
                  stepObj.getProperty('start_location'.toJS) as JSObject?;
              final endLocObj =
                  stepObj.getProperty('end_location'.toJS) as JSObject?;

              final pathProp = stepObj.getProperty('path'.toJS);
              final List<List<double>> stepPath = [];
              if (!pathProp.isUndefinedOrNull) {
                for (final ptObj in (pathProp as JSArray<JSObject>).toDart) {
                  final lat =
                      (ptObj.callMethod<JSNumber>('lat'.toJS)).toDartDouble;
                  final lng =
                      (ptObj.callMethod<JSNumber>('lng'.toJS)).toDartDouble;
                  stepPath.add([lat, lng]);
                }
              }

              final startLat = startLocObj != null
                  ? (startLocObj.callMethod<JSNumber>('lat'.toJS)).toDartDouble
                  : (stepPath.isNotEmpty ? stepPath.first[0] : 0.0);
              final startLng = startLocObj != null
                  ? (startLocObj.callMethod<JSNumber>('lng'.toJS)).toDartDouble
                  : (stepPath.isNotEmpty ? stepPath.first[1] : 0.0);
              final endLat = endLocObj != null
                  ? (endLocObj.callMethod<JSNumber>('lat'.toJS)).toDartDouble
                  : (stepPath.isNotEmpty ? stepPath.last[0] : 0.0);
              final endLng = endLocObj != null
                  ? (endLocObj.callMethod<JSNumber>('lng'.toJS)).toDartDouble
                  : (stepPath.isNotEmpty ? stepPath.last[1] : 0.0);

              parsedSteps.add({
                'instruction':
                    (stepObj.getProperty('instructions'.toJS) as JSString?)
                            ?.toDart ??
                        '',
                'maneuver':
                    (stepObj.getProperty('maneuver'.toJS) as JSString?)
                            ?.toDart ??
                        '',
                'distanceValue':
                    (stepDistObj?.getProperty('value'.toJS) as JSNumber?)
                            ?.toDartDouble ??
                        0.0,
                'distanceText':
                    (stepDistObj?.getProperty('text'.toJS) as JSString?)
                            ?.toDart ??
                        '',
                'durationValue':
                    (stepDurObj?.getProperty('value'.toJS) as JSNumber?)
                            ?.toDartInt ??
                        1,
                'durationText':
                    (stepDurObj?.getProperty('text'.toJS) as JSString?)
                            ?.toDart ??
                        '',
                'startLat': startLat,
                'startLng': startLng,
                'endLat': endLat,
                'endLng': endLng,
                'path': stepPath,
              });
            }

            parsedLegs.add({
              'startAddress':
                  (legObj.getProperty('start_address'.toJS) as JSString?)
                          ?.toDart ??
                      '',
              'endAddress':
                  (legObj.getProperty('end_address'.toJS) as JSString?)
                          ?.toDart ??
                      '',
              'distanceValue':
                  (distObj?.getProperty('value'.toJS) as JSNumber?)
                          ?.toDartDouble ??
                      0.0,
              'distanceText':
                  (distObj?.getProperty('text'.toJS) as JSString?)?.toDart ??
                      '',
              'durationValue':
                  (durObj?.getProperty('value'.toJS) as JSNumber?)?.toDartInt ??
                      0,
              'durationText':
                  (durObj?.getProperty('text'.toJS) as JSString?)?.toDart ?? '',
              'durationInTrafficValue':
                  (durTrafficObj?.getProperty('value'.toJS) as JSNumber?)
                      ?.toDartInt,
              'durationInTrafficText':
                  (durTrafficObj?.getProperty('text'.toJS) as JSString?)
                      ?.toDart,
              'steps': parsedSteps,
            });
          }

          final overviewPathProp = routeObj.getProperty('overview_path'.toJS);
          final List<List<double>> overviewPath = [];
          if (!overviewPathProp.isUndefinedOrNull) {
            for (final ptObj in (overviewPathProp as JSArray<JSObject>).toDart) {
              final lat = (ptObj.callMethod<JSNumber>('lat'.toJS)).toDartDouble;
              final lng = (ptObj.callMethod<JSNumber>('lng'.toJS)).toDartDouble;
              overviewPath.add([lat, lng]);
            }
          }

          parsedRoutes.add({
            'summary': summary,
            'legs': parsedLegs,
            'overviewPath': overviewPath,
          });
        }

        completer.complete({'routes': parsedRoutes});
      } catch (_) {
        if (!completer.isCompleted) completer.complete(null);
      }
    }

    service.callMethod<JSAny?>(
      'route'.toJS,
      request,
      onResult.toJS,
    );

    return await completer.future.timeout(
      const Duration(seconds: 7),
      onTimeout: () => null,
    );
  } catch (_) {
    return null;
  }
}

JSObject _latLngLiteral(double lat, double lng) {
  final obj = JSObject();
  obj.setProperty('lat'.toJS, lat.toJS);
  obj.setProperty('lng'.toJS, lng.toJS);
  return obj;
}
