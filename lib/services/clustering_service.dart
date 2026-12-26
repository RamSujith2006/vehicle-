import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../models/traffic_models.dart';

/// Density-based clustering (DBSCAN) and AI congestion scoring engine
/// that detects road traffic congestion directly from GPS trajectory data
/// without CCTV cameras or dedicated roadside sensors.
class ClusteringService {
  static const double _earthRadiusMeters = 6371000.0;
  static const double _freeFlowRefSpeedKmh = 52.0;

  /// Computes great-circle Haversine distance in meters between two coordinates.
  static double haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    final dLat = _toRad(lat2 - lat1);
    final dLon = _toRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRad(lat1)) *
            math.cos(_toRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return _earthRadiusMeters * c;
  }

  static double _toRad(double deg) => deg * math.pi / 180.0;

  /// Runs DBSCAN spatial density clustering on slow-moving GPS probe points
  /// and computes traffic density, average speed, AI congestion index, and
  /// overall network summary.
  TrafficAnalysisResult analyze({
    required List<GpsTrajectoryPoint> points,
    double epsilonMeters = 140.0,
    int minPoints = 4,
    double slowSpeedThresholdKmh = 28.0,
    String fallbackRoadName = 'Urban Corridor',
  }) {
    if (points.isEmpty) {
      return TrafficAnalysisResult(
        zones: const [],
        summary: RoadTrafficSummary.empty(),
        noisePoints: 0,
        slowPointsEvaluated: 0,
      );
    }

    // 1. Filter slow-moving observations to identify congestion hotspots
    final slowPoints = points
        .where((p) => p.speedKmh <= slowSpeedThresholdKmh)
        .toList();

    // 2. Run DBSCAN on slowPoints
    final labels = _runDbscan(
      slowPoints,
      epsilonMeters: epsilonMeters,
      minPoints: minPoints,
    );

    final clusters = <int, List<GpsTrajectoryPoint>>{};
    var noiseCount = 0;
    for (var i = 0; i < slowPoints.length; i++) {
      final label = labels[i];
      if (label < 0) {
        noiseCount++;
      } else {
        clusters.putIfAbsent(label, () => []).add(slowPoints[i]);
      }
    }

    // 3. Build CongestionZone objects with AI congestion scoring
    final zones = <CongestionZone>[];
    final sortedClusterEntries = clusters.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    var zoneSeq = 1;
    for (final entry in sortedClusterEntries) {
      final pts = entry.value;
      final zone = _buildZone(
        zoneIndex: zoneSeq++,
        clusterPoints: pts,
        allPoints: points,
        fallbackRoadName: fallbackRoadName,
      );
      zones.add(zone);
    }

    // Sort highest congestion severity first
    zones.sort((a, b) => b.congestionIndex.compareTo(a.congestionIndex));

    // 4. Compute network-wide summary metrics, histogram & trend
    final summary = _buildSummary(
      points: points,
      zones: zones,
    );

    return TrafficAnalysisResult(
      zones: zones,
      summary: summary,
      noisePoints: noiseCount,
      slowPointsEvaluated: slowPoints.length,
    );
  }

  /// Standard DBSCAN algorithm returning cluster IDs (>= 0) or -1 for noise.
  List<int> _runDbscan(
    List<GpsTrajectoryPoint> points, {
    required double epsilonMeters,
    required int minPoints,
  }) {
    final n = points.length;
    final labels = List<int>.filled(n, -2); // -2 = unvisited, -1 = noise
    var clusterId = 0;

    for (var i = 0; i < n; i++) {
      if (labels[i] != -2) continue;
      final neighbors = _regionQuery(points, i, epsilonMeters);
      if (neighbors.length < minPoints) {
        labels[i] = -1; // noise
        continue;
      }

      labels[i] = clusterId;
      final queue = List<int>.from(neighbors);
      final inQueue = Set<int>.from(neighbors);
      var head = 0;

      while (head < queue.length) {
        final q = queue[head++];
        if (labels[q] == -1) {
          labels[q] = clusterId;
        }
        if (labels[q] != -2) continue;
        labels[q] = clusterId;

        final qNeighbors = _regionQuery(points, q, epsilonMeters);
        if (qNeighbors.length >= minPoints) {
          for (final nb in qNeighbors) {
            if (inQueue.add(nb)) {
              queue.add(nb);
            }
          }
        }
      }

      clusterId++;
    }

    return labels;
  }

  List<int> _regionQuery(
    List<GpsTrajectoryPoint> points,
    int targetIndex,
    double epsilonMeters,
  ) {
    final target = points[targetIndex];
    final result = <int>[];
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      // Fast bounding box check before Haversine (~111km per deg lat)
      final dLat = (p.latitude - target.latitude).abs();
      if (dLat * 111320.0 > epsilonMeters) continue;

      final dist = haversineMeters(
        target.latitude,
        target.longitude,
        p.latitude,
        p.longitude,
      );
      if (dist <= epsilonMeters) {
        result.add(i);
      }
    }
    return result;
  }

  CongestionZone _buildZone({
    required int zoneIndex,
    required List<GpsTrajectoryPoint> clusterPoints,
    required List<GpsTrajectoryPoint> allPoints,
    required String fallbackRoadName,
  }) {
    final avgLat = clusterPoints.fold<double>(0, (s, p) => s + p.latitude) /
        clusterPoints.length;
    final avgLng = clusterPoints.fold<double>(0, (s, p) => s + p.longitude) /
        clusterPoints.length;
    final center = LatLng(avgLat, avgLng);

    final distances = clusterPoints
        .map(
          (p) => haversineMeters(avgLat, avgLng, p.latitude, p.longitude),
        )
        .toList()
      ..sort();
    final p90Dist = distances[(distances.length * 0.9).floor().clamp(0, distances.length - 1)];
    final radiusMeters = (p90Dist + 38.0).clamp(65.0, 420.0);

    // Count all unique vehicles passing through this zone radius (contextual density)
    final zoneAllPoints = allPoints.where((p) {
      return haversineMeters(avgLat, avgLng, p.latitude, p.longitude) <=
          radiusMeters;
    }).toList();

    final effectivePoints =
        zoneAllPoints.isNotEmpty ? zoneAllPoints : clusterPoints;

    final uniqueVehicles = effectivePoints.map((p) => p.vehicleId).toSet().length;
    final speeds = effectivePoints.map((p) => p.speedKmh).toList()..sort();
    final avgSpeed = speeds.reduce((a, b) => a + b) / speeds.length;
    final minSpeed = speeds.first;
    final maxSpeed = speeds.last;

    // Spatial density in vehicles / km^2
    final areaKm2 = math.max(
      0.015,
      (math.pi * radiusMeters * radiusMeters) / 1000000.0,
    );
    final densityPerKm2 = uniqueVehicles / areaKm2;

    // Speed variance (stop-and-go instability feature)
    final variance = speeds.fold<double>(
          0,
          (sum, v) => sum + math.pow(v - avgSpeed, 2),
        ) /
        speeds.length;
    final stdDev = math.sqrt(variance);

    // AI multi-feature congestion score (0..1)
    final speedDropFactor =
        ((_freeFlowRefSpeedKmh - avgSpeed) / _freeFlowRefSpeedKmh)
            .clamp(0.0, 1.0);
    final densityFactor = (densityPerKm2 / 140.0).clamp(0.0, 1.0);
    final stopGoFactor = (stdDev / 18.0).clamp(0.0, 1.0);
    final persistenceFactor = (clusterPoints.length / 22.0).clamp(0.0, 1.0);

    final rawScore = 0.50 * speedDropFactor +
        0.26 * densityFactor +
        0.12 * persistenceFactor +
        0.12 * stopGoFactor;
    final congestionIndex = rawScore.clamp(0.05, 0.99);

    // Determine dominant road name inside cluster
    final roadCounts = <String, int>{};
    for (final p in clusterPoints) {
      if (p.roadName.trim().isNotEmpty) {
        final key = p.roadName.trim();
        roadCounts[key] = (roadCounts[key] ?? 0) + 1;
      }
    }
    String roadName = fallbackRoadName;
    if (roadCounts.isNotEmpty) {
      final sortedRoads = roadCounts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      roadName = sortedRoads.first.key;
    }

    // Severity combining AI index and average speed
    TrafficSeverity severity;
    if (congestionIndex >= 0.72 || avgSpeed < 10) {
      severity = TrafficSeverity.severe;
    } else if (congestionIndex >= 0.52 || avgSpeed < 18) {
      severity = TrafficSeverity.heavy;
    } else if (congestionIndex >= 0.30 || avgSpeed < 34) {
      severity = TrafficSeverity.moderate;
    } else {
      severity = TrafficSeverity.freeFlow;
    }

    // Estimated delay across the congested segment (minutes)
    final segmentKm = (radiusMeters * 2.2) / 1000.0;
    final freeFlowMin = (segmentKm / _freeFlowRefSpeedKmh) * 60.0;
    final actualMin = (segmentKm / math.max(3.5, avgSpeed)) * 60.0;
    final delayMin = math.max(0.5, (actualMin - freeFlowMin) * 1.45);

    // AI confidence from sample count and multi-device corroboration
    final vehicleRatio = (uniqueVehicles / 6.0).clamp(0.0, 1.0);
    final sampleRatio = (clusterPoints.length / 18.0).clamp(0.0, 1.0);
    final confidence = (0.58 + 0.24 * vehicleRatio + 0.16 * sampleRatio)
        .clamp(0.55, 0.98);

    final recommendation = switch (severity) {
      TrafficSeverity.severe =>
        'Severe bottleneck detected ($uniqueVehicles vehicles, ${avgSpeed.toStringAsFixed(0)} km/h). Avoid this section and reroute via parallel arterial roads.',
      TrafficSeverity.heavy =>
        'Heavy slow-moving traffic cluster. Expect ~${delayMin.toStringAsFixed(0)} min delay; consider alternate corridors.',
      TrafficSeverity.moderate =>
        'Moderate congestion building up. Monitor speed trends before entering this road segment.',
      TrafficSeverity.freeFlow =>
        'Traffic moving smoothly through this monitored corridor.',
    };

    final latestTime = clusterPoints
        .map((p) => p.timestamp)
        .reduce((a, b) => a.isAfter(b) ? a : b);

    final hull = _computeExpandedHull(clusterPoints, center, radiusMeters);

    return CongestionZone(
      id: 'ZONE-$zoneIndex',
      label: 'Zone $zoneIndex',
      roadName: roadName,
      center: center,
      radiusMeters: radiusMeters,
      hullPoints: hull,
      vehicleCount: uniqueVehicles,
      pointCount: effectivePoints.length,
      avgSpeedKmh: avgSpeed,
      minSpeedKmh: minSpeed,
      maxSpeedKmh: maxSpeed,
      densityPerKm2: densityPerKm2,
      congestionIndex: congestionIndex,
      confidence: confidence,
      severity: severity,
      estimatedDelayMin: delayMin,
      detectedAt: latestTime,
      recommendation: recommendation,
    );
  }

  /// Computes a smooth convex hull around cluster points (expanded slightly for clear visualization).
  List<LatLng> _computeExpandedHull(
    List<GpsTrajectoryPoint> points,
    LatLng center,
    double fallbackRadiusMeters,
  ) {
    if (points.length < 3) {
      return _buildCirclePolygon(center, fallbackRadiusMeters, sides: 14);
    }

    final sorted = List<LatLng>.from(points.map((p) => p.latLng))
      ..sort((a, b) {
        final cmp = a.longitude.compareTo(b.longitude);
        return cmp != 0 ? cmp : a.latitude.compareTo(b.latitude);
      });

    double cross(LatLng o, LatLng a, LatLng b) {
      return (a.longitude - o.longitude) * (b.latitude - o.latitude) -
          (a.latitude - o.latitude) * (b.longitude - o.longitude);
    }

    final lower = <LatLng>[];
    for (final p in sorted) {
      while (lower.length >= 2 &&
          cross(lower[lower.length - 2], lower.last, p) <= 0) {
        lower.removeLast();
      }
      lower.add(p);
    }

    final upper = <LatLng>[];
    for (final p in sorted.reversed) {
      while (upper.length >= 2 &&
          cross(upper[upper.length - 2], upper.last, p) <= 0) {
        upper.removeLast();
      }
      upper.add(p);
    }

    lower.removeLast();
    upper.removeLast();
    final hull = [...lower, ...upper];
    if (hull.length < 3) {
      return _buildCirclePolygon(center, fallbackRadiusMeters, sides: 14);
    }

    // Expand hull slightly outward from centroid so edge points sit nicely inside
    return hull.map((p) {
      final dLat = p.latitude - center.latitude;
      final dLng = p.longitude - center.longitude;
      return LatLng(
        center.latitude + dLat * 1.28,
        center.longitude + dLng * 1.28,
      );
    }).toList();
  }

  List<LatLng> _buildCirclePolygon(
    LatLng center,
    double radiusMeters, {
    int sides = 16,
  }) {
    final pts = <LatLng>[];
    final latOffset = radiusMeters / 111320.0;
    final lngOffset =
        radiusMeters / (111320.0 * math.cos(_toRad(center.latitude)).abs().clamp(0.1, 1.0));
    for (var i = 0; i < sides; i++) {
      final angle = (2 * math.pi * i) / sides;
      pts.add(
        LatLng(
          center.latitude + latOffset * math.sin(angle),
          center.longitude + lngOffset * math.cos(angle),
        ),
      );
    }
    return pts;
  }

  RoadTrafficSummary _buildSummary({
    required List<GpsTrajectoryPoint> points,
    required List<CongestionZone> zones,
  }) {
    final uniqueVehicles = points.map((p) => p.vehicleId).toSet().length;
    final avgSpeed = points.fold<double>(0, (s, p) => s + p.speedKmh) / points.length;

    // Bounding area for network density estimate
    double minLat = points.first.latitude, maxLat = points.first.latitude;
    double minLng = points.first.longitude, maxLng = points.first.longitude;
    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    final widthM = math.max(
      180.0,
      haversineMeters(minLat, minLng, minLat, maxLng),
    );
    final heightM = math.max(
      180.0,
      haversineMeters(minLat, minLng, maxLat, minLng),
    );
    final bboxAreaKm2 = math.max(0.12, (widthM * heightM) / 1000000.0);
    final densityPerKm2 = uniqueVehicles / bboxAreaKm2;

    final severeCount =
        zones.where((z) => z.severity == TrafficSeverity.severe).length;
    final heavyCount =
        zones.where((z) => z.severity == TrafficSeverity.heavy).length;
    final moderateCount =
        zones.where((z) => z.severity == TrafficSeverity.moderate).length;

    // Speed buckets
    var b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0;
    for (final p in points) {
      if (p.speedKmh < 10) {
        b0++;
      } else if (p.speedKmh < 20) {
        b1++;
      } else if (p.speedKmh < 34) {
        b2++;
      } else if (p.speedKmh < 50) {
        b3++;
      } else {
        b4++;
      }
    }

    final freeFlowPct = ((b3 + b4) / points.length) * 100.0;
    final speedDrop =
        ((_freeFlowRefSpeedKmh - avgSpeed) / _freeFlowRefSpeedKmh)
            .clamp(0.0, 1.0);
    final clusterPenalty =
        ((severeCount * 0.16) + (heavyCount * 0.09) + (moderateCount * 0.04))
            .clamp(0.0, 0.45);
    final overallIndex =
        (0.62 * speedDrop + 0.38 * clusterPenalty).clamp(0.04, 0.99);

    final trendSeries = _buildTrendSeries(points);

    return RoadTrafficSummary(
      totalPoints: points.length,
      uniqueVehicles: uniqueVehicles,
      clusterCount: zones.length,
      severeCount: severeCount,
      heavyCount: heavyCount,
      moderateCount: moderateCount,
      avgNetworkSpeedKmh: avgSpeed,
      densityPerKm2: densityPerKm2,
      overallCongestionIndex: overallIndex,
      freeFlowPercent: freeFlowPct,
      speedBuckets: [
        SpeedBucket(
          label: '0-10',
          count: b0,
          color: TrafficSeverity.severe.color,
        ),
        SpeedBucket(
          label: '10-20',
          count: b1,
          color: TrafficSeverity.heavy.color,
        ),
        SpeedBucket(
          label: '20-34',
          count: b2,
          color: TrafficSeverity.moderate.color,
        ),
        SpeedBucket(
          label: '34-50',
          count: b3,
          color: const Color(0xFF22C55E),
        ),
        SpeedBucket(
          label: '50+',
          count: b4,
          color: TrafficSeverity.freeFlow.color,
        ),
      ],
      trendSeries: trendSeries,
      analyzedAt: DateTime.now(),
    );
  }

  List<TrafficTrendPoint> _buildTrendSeries(List<GpsTrajectoryPoint> points) {
    if (points.length < 4) return const [];
    final sorted = List<GpsTrajectoryPoint>.from(points)
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    final start = sorted.first.timestamp;
    final end = sorted.last.timestamp;
    final spanMs = end.difference(start).inMilliseconds;
    if (spanMs <= 0) return const [];

    const buckets = 8;
    final bucketMs = spanMs / buckets;
    final result = <TrafficTrendPoint>[];

    for (var i = 0; i < buckets; i++) {
      final tStart = start.add(Duration(milliseconds: (i * bucketMs).round()));
      final tEnd =
          start.add(Duration(milliseconds: ((i + 1) * bucketMs).round()));
      final slice = sorted.where((p) {
        final afterStart = !p.timestamp.isBefore(tStart);
        final beforeEnd =
            i == buckets - 1 ? !p.timestamp.isAfter(tEnd) : p.timestamp.isBefore(tEnd);
        return afterStart && beforeEnd;
      }).toList();

      if (slice.isEmpty) continue;
      final avgSpd =
          slice.fold<double>(0, (s, p) => s + p.speedKmh) / slice.length;
      final vehCount = slice.map((p) => p.vehicleId).toSet().length;
      final idx =
          ((_freeFlowRefSpeedKmh - avgSpd) / _freeFlowRefSpeedKmh)
              .clamp(0.05, 0.98);
      final hh = tStart.hour.toString().padLeft(2, '0');
      final mm = tStart.minute.toString().padLeft(2, '0');

      result.add(
        TrafficTrendPoint(
          timestamp: tStart,
          label: '$hh:$mm',
          avgSpeedKmh: avgSpd,
          congestionIndex: idx,
          activeVehicles: vehCount,
        ),
      );
    }

    return result;
  }
}
