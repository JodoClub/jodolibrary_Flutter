import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import '../utils/indian_states.dart';

class GeoPlace {
  final double latitude;
  final double longitude;
  final String? state;
  final String? city;
  final String? district;
  final String? pincode;
  final String? area;

  const GeoPlace({
    required this.latitude,
    required this.longitude,
    this.state,
    this.city,
    this.district,
    this.pincode,
    this.area,
  });
}

/// Service result holding coordinates or a user-friendly error reason.
class LocationResult {
  final Position? position;
  final bool isSuccess;
  final String? errorMessage;
  final bool isServiceDisabled;
  final bool isPermissionDenied;
  final bool isMockLocation;

  const LocationResult({
    this.position,
    required this.isSuccess,
    this.errorMessage,
    this.isServiceDisabled = false,
    this.isPermissionDenied = false,
    this.isMockLocation = false,
  });

  double? get latitude => position?.latitude;
  double? get longitude => position?.longitude;
}

/// Helper service for GPS Geofencing verification (100% Free, device-native GPS).
class LocationService {
  LocationService._();

  /// Gets the device's live GPS coordinates for geofence validation.
  static Future<LocationResult> getCurrentPosition() async {
    try {
      // 1. Verify device GPS service is turned on
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const LocationResult(
          isSuccess: false,
          isServiceDisabled: true,
          errorMessage: 'Device GPS / Location service is turned off. Please turn on GPS.',
        );
      }

      // 2. Check and request location permissions
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return const LocationResult(
            isSuccess: false,
            isPermissionDenied: true,
            errorMessage: 'Location permission denied. Location is required to verify library attendance.',
          );
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return const LocationResult(
          isSuccess: false,
          isPermissionDenied: true,
          errorMessage: 'Location permission permanently denied. Please allow location in App Settings.',
        );
      }

      // 3. Query current device GPS fix with 8-second safety timeout
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
        if (pos.isMocked) {
          return const LocationResult(
            isSuccess: false,
            isMockLocation: true,
            errorMessage:
                'Fake GPS / Mock Location detected. Please disable mock location apps to mark attendance.',
          );
        }
        return LocationResult(isSuccess: true, position: pos);
      } catch (_) {
        // Fallback to last known position if fresh fix timed out
        final lastKnown = await Geolocator.getLastKnownPosition();
        if (lastKnown != null) {
          if (lastKnown.isMocked) {
            return const LocationResult(
              isSuccess: false,
              isMockLocation: true,
              errorMessage:
                  'Fake GPS / Mock Location detected. Please disable mock location apps to mark attendance.',
            );
          }
          return LocationResult(isSuccess: true, position: lastKnown);
        }
        return const LocationResult(
          isSuccess: false,
          errorMessage: 'Could not obtain GPS fix. Please ensure you have a clear GPS signal.',
        );
      }
    } catch (e) {
      debugPrint('LocationService error: $e');
      return LocationResult(
        isSuccess: false,
        errorMessage: 'Location error: $e',
      );
    }
  }

  /// Reverse-geocodes GPS coordinates into native Android / OSM State, City, District, PIN Code & Area.
  static Future<GeoPlace?> reverseGeocodeCoordinates(double lat, double lng) async {
    String? state;
    String? city;
    String? district;
    String? pincode;
    String? area;

    // 1. Native Android Geocoder via MethodChannel
    try {
      const channel = MethodChannel('com.jodo.library/app_install');
      final raw = await channel
          .invokeMethod<Map<dynamic, dynamic>>('reverseGeocode', {
            'lat': lat,
            'lng': lng,
          })
          .timeout(const Duration(seconds: 5));
      if (raw != null) {
        state = IndianStates.normalize(raw['state']?.toString());
        city = raw['city']?.toString().trim();
        district = raw['district']?.toString().trim() ?? raw['area']?.toString().trim();
        pincode = raw['pincode']?.toString().trim();
        area = raw['area']?.toString().trim();
      }
    } catch (e) {
      debugPrint('Native reverseGeocode error: $e');
    }

    // 2. OpenStreetMap Nominatim Fallback if native geocoder returned null or empty
    if (city == null || city.isEmpty || state == null || state.isEmpty) {
      try {
        final uri = Uri.parse(
          'https://nominatim.openstreetmap.org/reverse?lat=$lat&lon=$lng&format=jsonv2',
        );
        final resp = await http.get(uri, headers: {
          'User-Agent': 'JodoLibrary-App/1.0',
          'Accept': 'application/json',
        }).timeout(const Duration(seconds: 4));

        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body) as Map<String, dynamic>;
          final addr = data['address'] as Map<String, dynamic>?;
          if (addr != null) {
            state ??= IndianStates.normalize(addr['state']?.toString());
            city ??= (addr['city'] ?? addr['town'] ?? addr['village'] ?? addr['city_district'])?.toString().trim();
            district ??= (addr['state_district'] ?? addr['county'] ?? addr['suburb'] ?? addr['district'])?.toString().trim();
            pincode ??= addr['postcode']?.toString().trim();
            area ??= (addr['suburb'] ?? addr['neighbourhood'] ?? addr['road'])?.toString().trim();
          }
        }
      } catch (e) {
        debugPrint('OSM reverse geocode fallback error: $e');
      }
    }

    return GeoPlace(
      latitude: lat,
      longitude: lng,
      state: state,
      city: (city != null && city.isNotEmpty) ? city : null,
      district: (district != null && district.isNotEmpty) ? district : null,
      pincode: (pincode != null && pincode.isNotEmpty) ? pincode : null,
      area: (area != null && area.isNotEmpty) ? area : null,
    );
  }

  /// Resolves device GPS + native reverse-geocoded State, City, District, Area & Pincode.
  static Future<GeoPlace?> getCurrentPlace({bool promptIfNeeded = false}) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        if (!promptIfNeeded) return null;
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
          return null;
        }
      } else if (permission == LocationPermission.deniedForever) {
        return null;
      }

      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 6),
          ),
        );
      } catch (_) {
        pos = await Geolocator.getLastKnownPosition();
      }
      if (pos == null) return null;

      return await reverseGeocodeCoordinates(pos.latitude, pos.longitude);
    } catch (e) {
      debugPrint('getCurrentPlace error: $e');
      return null;
    }
  }
}
