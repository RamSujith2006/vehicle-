import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'vanet_security_pipeline_service.dart';

class NearbyRoadNetwork {
  final LatLng center;
  final List<LatLng> primaryRoad;
  final List<LatLng> secondaryRoad;
  final List<LatLng> loopRoad;
  final String primaryRoadName;
  final String secondaryRoadName;
  final String areaLabel;
  final List<RealRoadSegment> realRoads;

  const NearbyRoadNetwork({
    required this.center,
    required this.primaryRoad,
    required this.secondaryRoad,
    required this.loopRoad,
    required this.primaryRoadName,
    required this.secondaryRoadName,
    required this.areaLabel,
    this.realRoads = const [],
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

  /// Fetches real nearby OpenStreetMap road geometry and named road segments
  /// around [center] via Overpass API, OSRM, and Photon reverse geocoding.
  Future<NearbyRoadNetwork?> fetchNearbyRoads(
    LatLng center, {
    String? cityHint,
  }) async {
    try {
      final lat = center.latitude;
      final lon = center.longitude;
      const dLat = 0.0030;
      const dLon = 0.0034;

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

      final results = await Future.wait([
        http.get(uri1).timeout(const Duration(seconds: 8)).catchError(
              (_) => http.Response('', 500),
            ),
        http.get(uri2).timeout(const Duration(seconds: 8)).catchError(
              (_) => http.Response('', 500),
            ),
        http.get(uriRev).timeout(const Duration(seconds: 8)).catchError(
              (_) => http.Response('', 500),
            ),
        _fetchOverpassRealRoads(lat, lon),
      ]);

      final r1 = _parseOsrmRoute(results[0] as http.Response);
      final r2 = _parseOsrmRoute(results[1] as http.Response);
      final rev = _parsePhotonReverse(results[2] as http.Response);
      final osmRoads = results[3] as List<RealRoadSegment>;

      final realRoads = <RealRoadSegment>[...osmRoads];

      // Add OSRM named road segments if Overpass returned few/no roads
      if (r1 != null && r1.points.length >= 2) {
        final existingNames =
            realRoads.map((e) => e.name.toLowerCase()).toSet();
        final primaryName = rev.street ??
            (r1.streetNames.isNotEmpty ? r1.streetNames.first : 'Main Road');
        if (!existingNames.contains(primaryName.toLowerCase())) {
          realRoads.insert(
            0,
            RealRoadSegment(
              id: 'osrm_primary',
              name: primaryName,
              roadType: 'primary',
              speedLimitKmh: 50,
              lanes: 2,
              lats: r1.points.map((p) => p.latitude).toList(),
              lngs: r1.points.map((p) => p.longitude).toList(),
              source: 'OSRM',
            ),
          );
          existingNames.add(primaryName.toLowerCase());
        }
        for (var i = 0; i < r1.streetNames.length && realRoads.length < 18; i++) {
          final n = r1.streetNames[i];
          if (!existingNames.contains(n.toLowerCase())) {
            realRoads.add(
              RealRoadSegment(
                id: 'osrm_r1_$i',
                name: n,
                roadType: 'secondary',
                speedLimitKmh: 40,
                lanes: 2,
                lats: r1.points.map((p) => p.latitude).toList(),
                lngs: r1.points.map((p) => p.longitude).toList(),
                source: 'OSRM',
              ),
            );
            existingNames.add(n.toLowerCase());
          }
        }
      }

      if (r2 != null && r2.points.length >= 2) {
        final existingNames =
            realRoads.map((e) => e.name.toLowerCase()).toSet();
        for (var i = 0; i < r2.streetNames.length && realRoads.length < 22; i++) {
          final n = r2.streetNames[i];
          if (!existingNames.contains(n.toLowerCase())) {
            realRoads.add(
              RealRoadSegment(
                id: 'osrm_r2_$i',
                name: n,
                roadType: 'secondary',
                speedLimitKmh: 40,
                lanes: 2,
                lats: r2.points.map((p) => p.latitude).toList(),
                lngs: r2.points.map((p) => p.longitude).toList(),
                source: 'OSRM',
              ),
            );
            existingNames.add(n.toLowerCase());
          }
        }
      }

      if (r1 == null && realRoads.isEmpty) return null;

      final primary = (r1 != null && r1.points.length >= 2)
          ? r1.points
          : List.generate(
              realRoads.first.lats.length,
              (i) => LatLng(
                realRoads.first.lats[i],
                realRoads.first.lngs[i],
              ),
            );
      final secondary = (r2 != null && r2.points.length >= 2)
          ? r2.points
          : (realRoads.length > 1
              ? List.generate(
                  realRoads[1].lats.length,
                  (i) => LatLng(
                    realRoads[1].lats[i],
                    realRoads[1].lngs[i],
                  ),
                )
              : primary);

      final loop = <LatLng>[
        ...primary.take((primary.length * 0.6).ceil()),
        ...secondary.skip((secondary.length * 0.4).floor()),
      ];

      final roadA = rev.street ??
          (realRoads.isNotEmpty
              ? realRoads.first.name
              : (r1 != null && r1.streetNames.isNotEmpty
                  ? r1.streetNames.first
                  : 'Main Road'));
      final roadB = realRoads.length > 1
          ? realRoads[1].name
          : (r2 != null && r2.streetNames.isNotEmpty
              ? r2.streetNames.first
              : (rev.locality ?? 'Cross Road'));
      final area = rev.area ?? cityHint ?? 'Live GPS Area';

      return NearbyRoadNetwork(
        center: primary[primary.length ~/ 2],
        primaryRoad: primary,
        secondaryRoad: secondary,
        loopRoad: loop.length >= 2 ? loop : primary,
        primaryRoadName: roadA,
        secondaryRoadName: roadB,
        areaLabel: area,
        realRoads: realRoads,
      );
    } catch (_) {
      return null;
    }
  }

  /// Queries OpenStreetMap Overpass API for actual named road ways within 800m.
  Future<List<RealRoadSegment>> _fetchOverpassRealRoads(
    double lat,
    double lon,
  ) async {
    try {
      final query =
          '[out:json][timeout:8];way(around:750,$lat,$lon)["highway"~"motorway|trunk|primary|secondary|tertiary|unclassified|residential"]["name"];out geom 20;';
      final uri = Uri.parse(
        'https://overpass-api.de/api/interpreter?data=${Uri.encodeQueryComponent(query)}',
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 9));
      if (resp.statusCode != 200) return const [];

      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final elements = json['elements'] as List<dynamic>?;
      if (elements == null || elements.isEmpty) return const [];

      final seenNames = <String>{};
      final segments = <RealRoadSegment>[];

      for (final el in elements) {
        if (el is! Map) continue;
        final tags = el['tags'] as Map<String, dynamic>?;
        final geom = el['geometry'] as List<dynamic>?;
        if (tags == null || geom == null || geom.length < 2) continue;

        final name = tags['name']?.toString().trim() ?? '';
        if (name.isEmpty || seenNames.contains(name.toLowerCase())) continue;
        seenNames.add(name.toLowerCase());

        final highway = tags['highway']?.toString() ?? 'road';
        final rawSpeed = tags['maxspeed']?.toString() ?? '';
        final parsedSpeed = int.tryParse(
          RegExp(r'\d+').firstMatch(rawSpeed)?.group(0) ?? '',
        );
        final speedLimit = parsedSpeed ?? _defaultSpeedLimit(highway);
        final rawLanes = int.tryParse(tags['lanes']?.toString() ?? '');
        final lanes = rawLanes ?? (highway == 'primary' || highway == 'trunk' ? 4 : 2);

        final lats = <double>[];
        final lngs = <double>[];
        for (final g in geom) {
          if (g is Map) {
            final pLat = (g['lat'] as num?)?.toDouble();
            final pLon = (g['lon'] as num?)?.toDouble();
            if (pLat != null && pLon != null) {
              lats.add(pLat);
              lngs.add(pLon);
            }
          }
        }
        if (lats.length < 2) continue;

        segments.add(
          RealRoadSegment(
            id: 'osm_${el['id']}',
            name: name,
            roadType: highway,
            speedLimitKmh: speedLimit,
            lanes: lanes,
            lats: lats,
            lngs: lngs,
            source: 'OpenStreetMap',
          ),
        );
      }

      return segments;
    } catch (_) {
      return const [];
    }
  }

  int _defaultSpeedLimit(String highway) {
    switch (highway) {
      case 'motorway':
        return 100;
      case 'trunk':
        return 80;
      case 'primary':
        return 60;
      case 'secondary':
        return 50;
      case 'tertiary':
        return 40;
      default:
        return 30;
    }
  }

  ({List<LatLng> points, List<String> streetNames})? _parseOsrmRoute(
    http.Response resp,
  ) {
    if (resp.statusCode != 200 || resp.body.isEmpty) return null;
    try {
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
        final steps =
            (legs.first as Map<String, dynamic>)['steps'] as List<dynamic>?;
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
    } catch (_) {
      return null;
    }
  }

  ({String? street, String? locality, String? area}) _parsePhotonReverse(
    http.Response resp,
  ) {
    if (resp.statusCode != 200 || resp.body.isEmpty) {
      return (street: null, locality: null, area: null);
    }
    try {
      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final features = json['features'] as List<dynamic>?;
      if (features == null || features.isEmpty) {
        return (street: null, locality: null, area: null);
      }
      final props = (features.first as Map<String, dynamic>)['properties']
          as Map<String, dynamic>?;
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
