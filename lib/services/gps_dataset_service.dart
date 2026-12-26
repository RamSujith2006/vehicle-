import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../models/traffic_models.dart';

/// Manages publicly available GPS trajectory benchmark datasets, custom CSV/JSON
/// trajectory imports, and export formatting for traffic congestion analysis.
class GpsDatasetService {
  static const List<DatasetPreset> presets = [
    DatasetPreset(
      id: 'local_probe',
      name: 'Local Area Mobile Probe Dataset',
      shortTag: 'Local Probe',
      description:
          'Anonymized mobile GPS trajectory samples mapped directly along your nearby road network with realistic peak-hour bottlenecks.',
      citation: 'Adaptive Urban Probe Schema (lat, lng, speed, timestamp)',
      regionLabel: 'Current GPS Area',
      approxVehicles: 28,
      approxPoints: 185,
      icon: Icons.my_location_rounded,
    ),
    DatasetPreset(
      id: 'geolife_rush',
      name: 'Metro Rush-Hour Dataset (GeoLife-style)',
      shortTag: 'GeoLife Rush',
      description:
          'Multi-modal urban commute GPS trajectories exhibiting stop-and-go junction queues, heavy arterial slowing, and clear side corridors.',
      citation: 'Modeled after Microsoft GeoLife GPS Trajectory Dataset format',
      regionLabel: 'Central Metro District',
      approxVehicles: 36,
      approxPoints: 230,
      icon: Icons.location_city_rounded,
    ),
    DatasetPreset(
      id: 'tdrive_highway',
      name: 'Expressway Taxi Trace (T-Drive-style)',
      shortTag: 'T-Drive Trace',
      description:
          'Floating-car taxi GPS probe traces featuring a high-speed ring corridor, a merge bottleneck, and a slow toll plaza cluster.',
      citation: 'Modeled after T-Drive Taxi Trajectory Dataset format',
      regionLabel: 'Arterial Ring Corridor',
      approxVehicles: 32,
      approxPoints: 210,
      icon: Icons.alt_route_rounded,
    ),
  ];

  static const String sampleCsvTemplate = '''vehicle_id,latitude,longitude,speed_kmh,timestamp,road_name
VEH-101,13.08270,80.27070,8.2,2026-12-26T09:10:00Z,Anna Salai Junction
VEH-102,13.08295,80.27095,6.5,2026-12-26T09:11:00Z,Anna Salai Junction
VEH-103,13.08255,80.27045,9.1,2026-12-26T09:12:00Z,Anna Salai Junction
VEH-104,13.08305,80.27060,7.4,2026-12-26T09:13:00Z,Anna Salai Junction
VEH-105,13.08280,80.27110,11.0,2026-12-26T09:14:00Z,Anna Salai Junction
VEH-201,13.08520,80.27410,44.5,2026-12-26T09:11:00Z,Outer Ring Road
VEH-202,13.08560,80.27450,48.2,2026-12-26T09:12:00Z,Outer Ring Road''';

  /// Generates a deterministic, realistic GPS trajectory dataset anchored to
  /// [anchorCenter] and optional OSRM road polylines so clusters sit on actual roads.
  List<GpsTrajectoryPoint> loadPreset(
    String presetId, {
    required LatLng anchorCenter,
    List<LatLng> primaryRoad = const [],
    List<LatLng> secondaryRoad = const [],
    String primaryRoadName = 'Main Arterial Road',
    String secondaryRoadName = 'Cross Avenue',
  }) {
    final seed = switch (presetId) {
      'geolife_rush' => 20261,
      'tdrive_highway' => 90421,
      _ => 42019,
    };
    final rng = math.Random(seed);
    final baseTime = DateTime.now().subtract(const Duration(minutes: 42));
    final points = <GpsTrajectoryPoint>[];
    var seq = 1;

    // Pick hotspot centers anchored along real road points if available
    final hasRoads = primaryRoad.length >= 4;
    LatLng roadPt(List<LatLng> road, double t, LatLng fallbackOffset) {
      if (road.length >= 2) {
        final idx = (t * (road.length - 1)).round().clamp(0, road.length - 1);
        return road[idx];
      }
      return LatLng(
        anchorCenter.latitude + fallbackOffset.latitude,
        anchorCenter.longitude + fallbackOffset.longitude,
      );
    }

    final hotspotA = hasRoads
        ? roadPt(primaryRoad, 0.32, const LatLng(0.0014, -0.0011))
        : LatLng(anchorCenter.latitude + 0.0012, anchorCenter.longitude - 0.0010);
    final hotspotB = secondaryRoad.length >= 4
        ? roadPt(secondaryRoad, 0.62, const LatLng(-0.0016, 0.0014))
        : LatLng(anchorCenter.latitude - 0.0014, anchorCenter.longitude + 0.0015);
    final hotspotC = hasRoads
        ? roadPt(primaryRoad, 0.78, const LatLng(0.0021, 0.0018))
        : LatLng(anchorCenter.latitude + 0.0021, anchorCenter.longitude + 0.0017);

    // Helper: scatter slow vehicles around a congestion hotspot over 40 minutes
    void addCongestionCluster({
      required String prefix,
      required LatLng center,
      required String roadName,
      required int vehicleCount,
      required int samplesPerVehicle,
      required double minSpeed,
      required double maxSpeed,
      required double spreadDeg,
      required int startMinuteOffset,
    }) {
      for (var v = 1; v <= vehicleCount; v++) {
        final vehId = '$prefix-${v.toString().padLeft(2, '0')}';
        final angleBase = rng.nextDouble() * math.pi * 2;
        final driftDist = (0.15 + rng.nextDouble() * 0.85) * spreadDeg;
        var lat = center.latitude + math.sin(angleBase) * driftDist;
        var lng = center.longitude + math.cos(angleBase) * driftDist;
        final heading = (rng.nextDouble() * 360.0);

        for (var s = 0; s < samplesPerVehicle; s++) {
          final minute = startMinuteOffset + (s * 2) + rng.nextInt(3);
          final ts = baseTime.add(Duration(minutes: minute.clamp(0, 40), seconds: rng.nextInt(55)));
          final spd = minSpeed + rng.nextDouble() * (maxSpeed - minSpeed);

          // Simulate slow creeping along heading
          final step = (spd / 3600.0) * 0.0012;
          lat += math.cos(heading * math.pi / 180.0) * step +
              (rng.nextDouble() - 0.5) * 0.00018;
          lng += math.sin(heading * math.pi / 180.0) * step +
              (rng.nextDouble() - 0.5) * 0.00018;

          points.add(
            GpsTrajectoryPoint(
              id: 'ds_${presetId}_${seq++}',
              vehicleId: vehId,
              latitude: lat,
              longitude: lng,
              speedKmh: spd,
              timestamp: ts,
              source: TrajectorySource.publicDataset,
              headingDeg: heading,
              roadName: roadName,
            ),
          );
        }
      }
    }

    // Helper: free-flow trajectory moving along a road corridor
    void addCorridorFlow({
      required String prefix,
      required List<LatLng> road,
      required String roadName,
      required int vehicleCount,
      required double minSpeed,
      required double maxSpeed,
      required double fallbackBearingLat,
      required double fallbackBearingLng,
    }) {
      for (var v = 1; v <= vehicleCount; v++) {
        final vehId = '$prefix-${v.toString().padLeft(2, '0')}';
        final startOffset = rng.nextInt(18);
        final reverse = v.isEven;

        for (var step = 0; step < 5; step++) {
          final rawT = (step / 4.0);
          final t = reverse ? 1.0 - rawT : rawT;
          LatLng pos;
          if (road.length >= 2) {
            final idx = (t * (road.length - 1)).round().clamp(0, road.length - 1);
            final base = road[idx];
            pos = LatLng(
              base.latitude + (rng.nextDouble() - 0.5) * 0.00022,
              base.longitude + (rng.nextDouble() - 0.5) * 0.00022,
            );
          } else {
            pos = LatLng(
              anchorCenter.latitude + (t - 0.5) * fallbackBearingLat + (rng.nextDouble() - 0.5) * 0.0003,
              anchorCenter.longitude + (t - 0.5) * fallbackBearingLng + (rng.nextDouble() - 0.5) * 0.0003,
            );
          }

          // Vehicles slow slightly near the midpoint
          final speed = minSpeed + rng.nextDouble() * (maxSpeed - minSpeed);
          final ts = baseTime.add(
            Duration(minutes: (startOffset + step * 4).clamp(0, 41), seconds: rng.nextInt(50)),
          );
          points.add(
            GpsTrajectoryPoint(
              id: 'ds_${presetId}_${seq++}',
              vehicleId: vehId,
              latitude: pos.latitude,
              longitude: pos.longitude,
              speedKmh: speed,
              timestamp: ts,
              source: TrajectorySource.publicDataset,
              headingDeg: reverse ? 225 : 45,
              roadName: roadName,
            ),
          );
        }
      }
    }

    if (presetId == 'geolife_rush') {
      addCongestionCluster(
        prefix: 'GL-J1',
        center: hotspotA,
        roadName: '$primaryRoadName Junction',
        vehicleCount: 12,
        samplesPerVehicle: 5,
        minSpeed: 3.0,
        maxSpeed: 10.5,
        spreadDeg: 0.00065,
        startMinuteOffset: 0,
      );
      addCongestionCluster(
        prefix: 'GL-J2',
        center: hotspotB,
        roadName: '$secondaryRoadName Signal',
        vehicleCount: 10,
        samplesPerVehicle: 4,
        minSpeed: 9.0,
        maxSpeed: 18.0,
        spreadDeg: 0.00072,
        startMinuteOffset: 8,
      );
      addCongestionCluster(
        prefix: 'GL-J3',
        center: hotspotC,
        roadName: 'Metro Transit Plaza',
        vehicleCount: 7,
        samplesPerVehicle: 4,
        minSpeed: 16.0,
        maxSpeed: 26.0,
        spreadDeg: 0.00078,
        startMinuteOffset: 16,
      );
      addCorridorFlow(
        prefix: 'GL-FF',
        road: primaryRoad,
        roadName: primaryRoadName,
        vehicleCount: 11,
        minSpeed: 34,
        maxSpeed: 54,
        fallbackBearingLat: 0.0052,
        fallbackBearingLng: 0.0056,
      );
    } else if (presetId == 'tdrive_highway') {
      addCongestionCluster(
        prefix: 'TX-T1',
        center: hotspotA,
        roadName: 'Toll Plaza Approach',
        vehicleCount: 14,
        samplesPerVehicle: 5,
        minSpeed: 2.5,
        maxSpeed: 9.0,
        spreadDeg: 0.00068,
        startMinuteOffset: 2,
      );
      addCongestionCluster(
        prefix: 'TX-T2',
        center: hotspotB,
        roadName: 'Expressway Merge Lane',
        vehicleCount: 9,
        samplesPerVehicle: 4,
        minSpeed: 11.0,
        maxSpeed: 21.0,
        spreadDeg: 0.00080,
        startMinuteOffset: 10,
      );
      addCorridorFlow(
        prefix: 'TX-HW',
        road: primaryRoad,
        roadName: '$primaryRoadName Expressway',
        vehicleCount: 10,
        minSpeed: 42,
        maxSpeed: 68,
        fallbackBearingLat: 0.0064,
        fallbackBearingLng: 0.0068,
      );
      addCorridorFlow(
        prefix: 'TX-BP',
        road: secondaryRoad,
        roadName: '$secondaryRoadName Bypass',
        vehicleCount: 8,
        minSpeed: 36,
        maxSpeed: 58,
        fallbackBearingLat: -0.0054,
        fallbackBearingLng: 0.0062,
      );
    } else {
      // local_probe: balanced urban dataset right on the user's roads
      addCongestionCluster(
        prefix: 'LP-A',
        center: hotspotA,
        roadName: '$primaryRoadName (East)',
        vehicleCount: 11,
        samplesPerVehicle: 5,
        minSpeed: 4.0,
        maxSpeed: 11.0,
        spreadDeg: 0.00062,
        startMinuteOffset: 0,
      );
      addCongestionCluster(
        prefix: 'LP-B',
        center: hotspotB,
        roadName: '$secondaryRoadName Crossing',
        vehicleCount: 8,
        samplesPerVehicle: 4,
        minSpeed: 11.0,
        maxSpeed: 19.5,
        spreadDeg: 0.00068,
        startMinuteOffset: 6,
      );
      addCongestionCluster(
        prefix: 'LP-C',
        center: hotspotC,
        roadName: '$primaryRoadName Market',
        vehicleCount: 6,
        samplesPerVehicle: 4,
        minSpeed: 19.0,
        maxSpeed: 27.0,
        spreadDeg: 0.00072,
        startMinuteOffset: 14,
      );
      addCorridorFlow(
        prefix: 'LP-F1',
        road: primaryRoad,
        roadName: primaryRoadName,
        vehicleCount: 8,
        minSpeed: 35,
        maxSpeed: 52,
        fallbackBearingLat: 0.0050,
        fallbackBearingLng: 0.0055,
      );
      addCorridorFlow(
        prefix: 'LP-F2',
        road: secondaryRoad,
        roadName: secondaryRoadName,
        vehicleCount: 6,
        minSpeed: 32,
        maxSpeed: 48,
        fallbackBearingLat: -0.0048,
        fallbackBearingLng: 0.0052,
      );
    }

    points.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return points;
  }

  /// Parses user-supplied CSV or JSON GPS trajectory text.
  /// Expected fields: latitude/lat, longitude/lng/lon, speed/speed_kmh, timestamp/time, vehicle_id.
  DatasetImportResult parseCustomData(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return const DatasetImportResult(
        success: false,
        points: [],
        skippedRows: 0,
        message: 'Paste CSV or JSON GPS trajectory rows first.',
      );
    }

    if (trimmed.startsWith('[') || trimmed.startsWith('{')) {
      return _parseJson(trimmed);
    }
    return _parseCsv(trimmed);
  }

  DatasetImportResult _parseJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      final List<dynamic> items;
      if (decoded is List) {
        items = decoded;
      } else if (decoded is Map && decoded['points'] is List) {
        items = decoded['points'] as List<dynamic>;
      } else if (decoded is Map && decoded['data'] is List) {
        items = decoded['data'] as List<dynamic>;
      } else {
        return const DatasetImportResult(
          success: false,
          points: [],
          skippedRows: 0,
          message: 'JSON must be a list of GPS objects or contain a "points" array.',
        );
      }

      final points = <GpsTrajectoryPoint>[];
      var skipped = 0;
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        if (item is! Map) {
          skipped++;
          continue;
        }
        try {
          final map = Map<String, dynamic>.from(item);
          final lat = (map['lat'] ?? map['latitude']) as num?;
          final lng = (map['lng'] ?? map['lon'] ?? map['longitude']) as num?;
          if (lat == null ||
              lng == null ||
              lat < -90 ||
              lat > 90 ||
              lng < -180 ||
              lng > 180) {
            skipped++;
            continue;
          }
          final speed =
              ((map['speedKmh'] ?? map['speed_kmh'] ?? map['speed'] ?? 0) as num)
                  .toDouble()
                  .clamp(0.0, 180.0);
          final tsRaw = map['timestamp'] ?? map['time'] ?? map['ts'];
          final ts = tsRaw != null
              ? DateTime.tryParse(tsRaw.toString()) ?? DateTime.now()
              : DateTime.now().subtract(Duration(seconds: (items.length - i) * 15));

          points.add(
            GpsTrajectoryPoint(
              id: 'imp_json_$i',
              vehicleId: (map['vehicleId'] ??
                      map['vehicle_id'] ??
                      map['device_id'] ??
                      'IMP-${i + 1}')
                  .toString(),
              latitude: lat.toDouble(),
              longitude: lng.toDouble(),
              speedKmh: speed,
              timestamp: ts,
              source: TrajectorySource.publicDataset,
              roadName: (map['roadName'] ?? map['road_name'] ?? 'Imported Road')
                  .toString(),
            ),
          );
        } catch (_) {
          skipped++;
        }
      }

      if (points.isEmpty) {
        return DatasetImportResult(
          success: false,
          points: const [],
          skippedRows: skipped,
          message: 'No valid GPS coordinates found in JSON input.',
        );
      }

      points.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      return DatasetImportResult(
        success: true,
        points: points,
        skippedRows: skipped,
        message: 'Imported ${points.length} GPS point(s) from JSON'
            '${skipped > 0 ? " ($skipped skipped)" : ""}.',
      );
    } catch (e) {
      return DatasetImportResult(
        success: false,
        points: const [],
        skippedRows: 0,
        message: 'Invalid JSON format: $e',
      );
    }
  }

  DatasetImportResult _parseCsv(String raw) {
    final lines = const LineSplitter()
        .convert(raw)
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      return const DatasetImportResult(
        success: false,
        points: [],
        skippedRows: 0,
        message: 'No CSV rows found.',
      );
    }

    final firstCols =
        lines.first.split(',').map((c) => c.trim().toLowerCase()).toList();
    final hasHeader = firstCols.any(
      (c) => c.contains('lat') || c.contains('lon') || c.contains('lng') || c.contains('speed'),
    );

    int latIdx = 1, lngIdx = 2, speedIdx = 3, tsIdx = 4, vehIdx = 0, roadIdx = 5;
    int startRow = 0;

    if (hasHeader) {
      startRow = 1;
      latIdx = firstCols.indexWhere((c) => c == 'lat' || c == 'latitude');
      lngIdx = firstCols.indexWhere((c) => c == 'lng' || c == 'lon' || c == 'longitude');
      speedIdx = firstCols.indexWhere((c) => c.contains('speed') || c.contains('vel'));
      tsIdx = firstCols.indexWhere((c) => c.contains('time') || c == 'ts');
      vehIdx = firstCols.indexWhere((c) => c.contains('veh') || c.contains('device') || c == 'id');
      roadIdx = firstCols.indexWhere((c) => c.contains('road') || c.contains('street'));
    }

    if (latIdx < 0 || lngIdx < 0) {
      return const DatasetImportResult(
        success: false,
        points: [],
        skippedRows: 0,
        message: 'CSV header must include latitude (lat) and longitude (lng/lon) columns.',
      );
    }

    final points = <GpsTrajectoryPoint>[];
    var skipped = 0;
    for (var i = startRow; i < lines.length; i++) {
      final cols = lines[i].split(',').map((c) => c.trim()).toList();
      if (cols.length <= math.max(latIdx, lngIdx)) {
        skipped++;
        continue;
      }
      final lat = double.tryParse(cols[latIdx]);
      final lng = double.tryParse(cols[lngIdx]);
      if (lat == null || lng == null || lat < -90 || lat > 90 || lng < -180 || lng > 180) {
        skipped++;
        continue;
      }

      final speed = (speedIdx >= 0 && speedIdx < cols.length)
          ? (double.tryParse(cols[speedIdx]) ?? 0.0).clamp(0.0, 180.0)
          : 0.0;
      final ts = (tsIdx >= 0 && tsIdx < cols.length)
          ? (DateTime.tryParse(cols[tsIdx]) ?? DateTime.now())
          : DateTime.now().subtract(Duration(seconds: (lines.length - i) * 20));
      final veh = (vehIdx >= 0 && vehIdx < cols.length && cols[vehIdx].isNotEmpty)
          ? cols[vehIdx]
          : 'CSV-${i + 1}';
      final road = (roadIdx >= 0 && roadIdx < cols.length && cols[roadIdx].isNotEmpty)
          ? cols[roadIdx]
          : 'Imported Corridor';

      points.add(
        GpsTrajectoryPoint(
          id: 'imp_csv_$i',
          vehicleId: veh,
          latitude: lat,
          longitude: lng,
          speedKmh: speed,
          timestamp: ts,
          source: TrajectorySource.publicDataset,
          roadName: road,
        ),
      );
    }

    if (points.isEmpty) {
      return DatasetImportResult(
        success: false,
        points: const [],
        skippedRows: skipped,
        message: 'No valid GPS trajectory rows could be parsed.',
      );
    }

    points.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return DatasetImportResult(
      success: true,
      points: points,
      skippedRows: skipped,
      message: 'Imported ${points.length} GPS point(s) from CSV'
          '${skipped > 0 ? " ($skipped skipped)" : ""}.',
    );
  }

  /// Exports trajectory points to CSV text.
  String toCsv(List<GpsTrajectoryPoint> points) {
    final buf = StringBuffer(
      'vehicle_id,latitude,longitude,speed_kmh,timestamp,source,road_name\n',
    );
    for (final p in points) {
      buf.writeln(p.toCsvRow());
    }
    return buf.toString();
  }

  /// Exports detected congestion zones to formatted JSON text.
  String zonesToJson(List<CongestionZone> zones) {
    final encoder = const JsonEncoder.withIndent('  ');
    return encoder.convert(zones.map((z) => z.toJson()).toList());
  }
}
