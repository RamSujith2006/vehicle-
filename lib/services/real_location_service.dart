import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class NearbyRoadNetwork {
  final LatLng center;
  final List<LatLng> primaryRoad;
  final List<LatLng> secondaryRoad;
  final List<LatLng> loopRoad;
  final String primaryRoadName;
  final String secondaryRoadName;
  final String areaLabel;

  const NearbyRoadNetwork({
    required this.center,
    required this.primaryRoad,
    required this.secondaryRoad,
    required this.loopRoad,
    required this.primaryRoadName,
    required this.secondaryRoadName,
    required this.areaLabel,
  });
}

class RealLocationService {
  /// Resolves the user's real GPS position, falling back to IP geolocation on desktop/blocked browsers.
  Future<({LatLng position, bool fromGps, String? city})>
      resolveCurrentLocation() async {
    // 1. Try device/browser GPS first
    try {
      final serviceEnabled =
          kIsWeb || await Geolocator.isLocationServiceEnabled();
      if (serviceEnabled) {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.whileInUse ||
            permission == LocationPermission.always) {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 7),
            ),
          );
          return (
            position: LatLng(pos.latitude, pos.longitude),
            fromGps: true,
            city: null,
          );
        }
      }
    } catch (_) {
      // Fall through to IP geolocation
    }

    // 2. Fallback to HTTPS IP geolocation (CORS enabled)
    try {
      final resp = await http
          .get(Uri.parse('https://ipwho.is/'))
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          final lat = (data['latitude'] as num?)?.toDouble();
          final lon = (data['longitude'] as num?)?.toDouble();
          final city = data['city']?.toString();
          if (lat != null && lon != null) {
            return (
              position: LatLng(lat, lon),
              fromGps: false,
              city: city,
            );
          }
        }
      }
    } catch (_) {
      // Handled by caller fallback
    }

    return (
      position: const LatLng(13.0827, 80.2707),
      fromGps: false,
      city: 'Local Area',
    );
  }

  /// Fetches real nearby OpenStreetMap road centerlines around [center] via OSRM + Photon.
  Future<NearbyRoadNetwork?> fetchNearbyRoads(
    LatLng center, {
    String? cityHint,
  }) async {
    try {
      final lat = center.latitude;
      final lon = center.longitude;
      const dLat = 0.0028;
      const dLon = 0.0032;

      final uri1 = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${lon - dLon},${lat - dLat};${lon + dLon},${lat + dLat}'
        '?overview=full&geometries=geojson&steps=true',
      );
      final uri2 = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${lon - dLon},${lat + dLat};${lon + dLon},${lat - dLat}'
        '?overview=full&geometries=geojson&steps=true',
      );
      final uriRev = Uri.parse(
        'https://photon.komoot.io/reverse?lon=$lon&lat=$lat',
      );

      final responses = await Future.wait([
        http.get(uri1).timeout(const Duration(seconds: 7)),
        http.get(uri2).timeout(const Duration(seconds: 7)),
        http.get(uriRev).timeout(const Duration(seconds: 7)),
      ]);

      final r1 = _parseOsrmRoute(responses[0]);
      final r2 = _parseOsrmRoute(responses[1]);
      final rev = _parsePhotonReverse(responses[2]);

      if (r1 == null || r1.points.length < 2) return null;

      final primary = r1.points;
      final secondary =
          (r2 != null && r2.points.length >= 2) ? r2.points : primary;

      // Build a multi-block loop combining segments from both real roads
      final loop = <LatLng>[
        ...primary.take((primary.length * 0.6).ceil()),
        ...secondary.skip((secondary.length * 0.4).floor()),
      ];

      final roadA = rev.street ??
          (r1.streetNames.isNotEmpty ? r1.streetNames.first : 'Main Road');
      final roadB = r2 != null && r2.streetNames.isNotEmpty
          ? r2.streetNames.firstWhere(
              (n) => n != roadA,
              orElse: () => r2.streetNames.first,
            )
          : (rev.locality ?? 'Cross Road');
      final area = rev.area ?? cityHint ?? 'Live GPS Area';

      final midPoint = primary[primary.length ~/ 2];

      return NearbyRoadNetwork(
        center: midPoint,
        primaryRoad: primary,
        secondaryRoad: secondary,
        loopRoad: loop.length >= 2 ? loop : primary,
        primaryRoadName: roadA,
        secondaryRoadName: roadB,
        areaLabel: area,
      );
    } catch (_) {
      return null;
    }
  }

  ({List<LatLng> points, List<String> streetNames})? _parseOsrmRoute(
    http.Response resp,
  ) {
    if (resp.statusCode != 200) return null;
    final json = jsonDecode(resp.body) as Map<String, dynamic>;
    final routes = json['routes'] as List<dynamic>?;
    if (routes == null || routes.isEmpty) return null;

    final route0 = routes.first as Map<String, dynamic>;
    final geom = route0['geometry'] as Map<String, dynamic>?;
    final coords = geom?['coordinates'] as List<dynamic>?;
    if (coords == null || coords.isEmpty) return null;

    final points = coords
        .map((c) {
          final pair = c as List<dynamic>;
          return LatLng(
            (pair[1] as num).toDouble(),
            (pair[0] as num).toDouble(),
          );
        })
        .toList();

    final names = <String>[];
    final legs = route0['legs'] as List<dynamic>?;
    if (legs != null && legs.isNotEmpty) {
      final steps = (legs.first as Map<String, dynamic>)['steps'] as List<dynamic>?;
      if (steps != null) {
        for (final s in steps) {
          final name = (s as Map<String, dynamic>)['name']?.toString().trim();
          if (name != null && name.isNotEmpty && !names.contains(name)) {
            names.add(name);
          }
        }
      }
    }

    return (points: points, streetNames: names);
  }

  ({String? street, String? locality, String? area}) _parsePhotonReverse(
    http.Response resp,
  ) {
    if (resp.statusCode != 200) {
      return (street: null, locality: null, area: null);
    }
    try {
      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final features = json['features'] as List<dynamic>?;
      if (features == null || features.isEmpty) {
        return (street: null, locality: null, area: null);
      }
      final props =
          (features.first as Map<String, dynamic>)['properties'] as Map<String, dynamic>?;
      if (props == null) {
        return (street: null, locality: null, area: null);
      }
      final street = props['street']?.toString() ?? props['name']?.toString();
      final locality =
          props['locality']?.toString() ?? props['district']?.toString();
      final city = props['city']?.toString() ?? props['county']?.toString();
      final area = [locality, city]
          .where((e) => e != null && e.isNotEmpty)
          .join(', ');
      return (
        street: street,
        locality: locality,
        area: area.isEmpty ? null : area,
      );
    } catch (_) {
      return (street: null, locality: null, area: null);
    }
  }
}
