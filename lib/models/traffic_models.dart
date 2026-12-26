import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// Source from which a GPS trajectory point was collected.
enum TrajectorySource {
  mobileGps,
  publicDataset,
  peerShared,
}

extension TrajectorySourceX on TrajectorySource {
  String get label {
    switch (this) {
      case TrajectorySource.mobileGps:
        return 'Mobile GPS';
      case TrajectorySource.publicDataset:
        return 'Public Dataset';
      case TrajectorySource.peerShared:
        return 'Peer GPS';
    }
  }
}

/// Colour-coded road congestion severity levels.
enum TrafficSeverity {
  freeFlow,
  moderate,
  heavy,
  severe,
}

extension TrafficSeverityX on TrafficSeverity {
  String get label {
    switch (this) {
      case TrafficSeverity.freeFlow:
        return 'Free Flow';
      case TrafficSeverity.moderate:
        return 'Moderate';
      case TrafficSeverity.heavy:
        return 'Heavy';
      case TrafficSeverity.severe:
        return 'Severe';
    }
  }

  String get shortLabel {
    switch (this) {
      case TrafficSeverity.freeFlow:
        return 'Free';
      case TrafficSeverity.moderate:
        return 'Mod';
      case TrafficSeverity.heavy:
        return 'Heavy';
      case TrafficSeverity.severe:
        return 'Severe';
    }
  }

  Color get color {
    switch (this) {
      case TrafficSeverity.freeFlow:
        return const Color(0xFF16A34A); // Green
      case TrafficSeverity.moderate:
        return const Color(0xFFF59E0B); // Amber
      case TrafficSeverity.heavy:
        return const Color(0xFFEA580C); // Orange
      case TrafficSeverity.severe:
        return const Color(0xFFDC2626); // Red
    }
  }

  Color get softColor {
    switch (this) {
      case TrafficSeverity.freeFlow:
        return const Color(0xFFDCFCE7);
      case TrafficSeverity.moderate:
        return const Color(0xFFFEF3C7);
      case TrafficSeverity.heavy:
        return const Color(0xFFFFEDD5);
      case TrafficSeverity.severe:
        return const Color(0xFFFEE2E2);
    }
  }

  bool get isCongested =>
      this == TrafficSeverity.heavy || this == TrafficSeverity.severe;

  static TrafficSeverity fromSpeed(double speedKmh) {
    if (speedKmh < 10) return TrafficSeverity.severe;
    if (speedKmh < 18) return TrafficSeverity.heavy;
    if (speedKmh < 34) return TrafficSeverity.moderate;
    return TrafficSeverity.freeFlow;
  }
}

/// Single GPS trajectory observation collected from a mobile device or dataset.
class GpsTrajectoryPoint {
  final String id;
  final String vehicleId;
  final double latitude;
  final double longitude;
  final double speedKmh;
  final DateTime timestamp;
  final TrajectorySource source;
  final double headingDeg;
  final String roadName;

  const GpsTrajectoryPoint({
    required this.id,
    required this.vehicleId,
    required this.latitude,
    required this.longitude,
    required this.speedKmh,
    required this.timestamp,
    required this.source,
    this.headingDeg = 0,
    this.roadName = '',
  });

  LatLng get latLng => LatLng(latitude, longitude);

  TrafficSeverity get speedSeverity => TrafficSeverityX.fromSpeed(speedKmh);

  Map<String, dynamic> toJson() => {
        'id': id,
        'vehicleId': vehicleId,
        'lat': latitude,
        'lng': longitude,
        'speedKmh': double.parse(speedKmh.toStringAsFixed(2)),
        'timestamp': timestamp.toIso8601String(),
        'source': source.name,
        'headingDeg': double.parse(headingDeg.toStringAsFixed(1)),
        'roadName': roadName,
      };

  String toCsvRow() {
    final safeRoad = roadName.replaceAll(',', ' ');
    return '$vehicleId,${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)},'
        '${speedKmh.toStringAsFixed(1)},${timestamp.toIso8601String()},${source.name},$safeRoad';
  }

  factory GpsTrajectoryPoint.fromJson(Map<String, dynamic> json) {
    return GpsTrajectoryPoint(
      id: json['id']?.toString() ??
          'pt_${DateTime.now().microsecondsSinceEpoch}',
      vehicleId: json['vehicleId']?.toString() ??
          json['vehicle_id']?.toString() ??
          'veh_unknown',
      latitude: ((json['lat'] ?? json['latitude']) as num).toDouble(),
      longitude:
          ((json['lng'] ?? json['lon'] ?? json['longitude']) as num).toDouble(),
      speedKmh: ((json['speedKmh'] ?? json['speed'] ?? 0) as num).toDouble(),
      timestamp: json['timestamp'] != null
          ? DateTime.tryParse(json['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
      source: TrajectorySource.values.firstWhere(
        (s) => s.name == json['source']?.toString(),
        orElse: () => TrajectorySource.publicDataset,
      ),
      headingDeg: ((json['headingDeg'] ?? json['heading'] ?? 0) as num).toDouble(),
      roadName: json['roadName']?.toString() ?? '',
    );
  }
}

/// A road congestion zone identified by DBSCAN density-based clustering + AI scoring.
class CongestionZone {
  final String id;
  final String label;
  final String roadName;
  final LatLng center;
  final double radiusMeters;
  final List<LatLng> hullPoints;
  final int vehicleCount;
  final int pointCount;
  final double avgSpeedKmh;
  final double minSpeedKmh;
  final double maxSpeedKmh;
  final double densityPerKm2;
  final double congestionIndex; // 0.0 (clear) -> 1.0 (gridlock)
  final double confidence; // 0.0 -> 1.0
  final TrafficSeverity severity;
  final double estimatedDelayMin;
  final DateTime detectedAt;
  final String recommendation;

  const CongestionZone({
    required this.id,
    required this.label,
    required this.roadName,
    required this.center,
    required this.radiusMeters,
    required this.hullPoints,
    required this.vehicleCount,
    required this.pointCount,
    required this.avgSpeedKmh,
    required this.minSpeedKmh,
    required this.maxSpeedKmh,
    required this.densityPerKm2,
    required this.congestionIndex,
    required this.confidence,
    required this.severity,
    required this.estimatedDelayMin,
    required this.detectedAt,
    required this.recommendation,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'roadName': roadName,
        'centerLat': double.parse(center.latitude.toStringAsFixed(6)),
        'centerLng': double.parse(center.longitude.toStringAsFixed(6)),
        'radiusMeters': double.parse(radiusMeters.toStringAsFixed(1)),
        'vehicleCount': vehicleCount,
        'pointCount': pointCount,
        'avgSpeedKmh': double.parse(avgSpeedKmh.toStringAsFixed(1)),
        'densityPerKm2': double.parse(densityPerKm2.toStringAsFixed(1)),
        'congestionIndex': double.parse(congestionIndex.toStringAsFixed(3)),
        'confidence': double.parse(confidence.toStringAsFixed(2)),
        'severity': severity.name,
        'estimatedDelayMin': double.parse(estimatedDelayMin.toStringAsFixed(1)),
        'detectedAt': detectedAt.toIso8601String(),
        'recommendation': recommendation,
      };
}

/// Speed distribution bin for analytics bar chart.
class SpeedBucket {
  final String label;
  final int count;
  final Color color;

  const SpeedBucket({
    required this.label,
    required this.count,
    required this.color,
  });
}

/// Time-series point representing traffic evolution across a replay window.
class TrafficTrendPoint {
  final DateTime timestamp;
  final String label;
  final double avgSpeedKmh;
  final double congestionIndex;
  final int activeVehicles;

  const TrafficTrendPoint({
    required this.timestamp,
    required this.label,
    required this.avgSpeedKmh,
    required this.congestionIndex,
    required this.activeVehicles,
  });
}

/// Aggregate KPIs produced by the traffic analysis engine.
class RoadTrafficSummary {
  final int totalPoints;
  final int uniqueVehicles;
  final int clusterCount;
  final int severeCount;
  final int heavyCount;
  final int moderateCount;
  final double avgNetworkSpeedKmh;
  final double densityPerKm2;
  final double overallCongestionIndex; // 0.0 -> 1.0
  final double freeFlowPercent;
  final List<SpeedBucket> speedBuckets;
  final List<TrafficTrendPoint> trendSeries;
  final DateTime analyzedAt;

  const RoadTrafficSummary({
    required this.totalPoints,
    required this.uniqueVehicles,
    required this.clusterCount,
    required this.severeCount,
    required this.heavyCount,
    required this.moderateCount,
    required this.avgNetworkSpeedKmh,
    required this.densityPerKm2,
    required this.overallCongestionIndex,
    required this.freeFlowPercent,
    required this.speedBuckets,
    required this.trendSeries,
    required this.analyzedAt,
  });

  TrafficSeverity get overallSeverity {
    if (totalPoints == 0) return TrafficSeverity.freeFlow;
    if (overallCongestionIndex >= 0.72 || severeCount >= 2) {
      return TrafficSeverity.severe;
    }
    if (overallCongestionIndex >= 0.50 || heavyCount >= 2 || severeCount == 1) {
      return TrafficSeverity.heavy;
    }
    if (overallCongestionIndex >= 0.28 || moderateCount > 0) {
      return TrafficSeverity.moderate;
    }
    return TrafficSeverity.freeFlow;
  }

  static RoadTrafficSummary empty() => RoadTrafficSummary(
        totalPoints: 0,
        uniqueVehicles: 0,
        clusterCount: 0,
        severeCount: 0,
        heavyCount: 0,
        moderateCount: 0,
        avgNetworkSpeedKmh: 0,
        densityPerKm2: 0,
        overallCongestionIndex: 0,
        freeFlowPercent: 0,
        speedBuckets: const [],
        trendSeries: const [],
        analyzedAt: DateTime.now(),
      );
}

/// Metadata describing an available public or imported GPS trajectory dataset.
class DatasetPreset {
  final String id;
  final String name;
  final String shortTag;
  final String description;
  final String citation;
  final String regionLabel;
  final int approxVehicles;
  final int approxPoints;
  final IconData icon;

  const DatasetPreset({
    required this.id,
    required this.name,
    required this.shortTag,
    required this.description,
    required this.citation,
    required this.regionLabel,
    required this.approxVehicles,
    required this.approxPoints,
    required this.icon,
  });
}

/// Result returned when importing custom CSV or JSON trajectory text.
class DatasetImportResult {
  final bool success;
  final List<GpsTrajectoryPoint> points;
  final int skippedRows;
  final String message;

  const DatasetImportResult({
    required this.success,
    required this.points,
    required this.skippedRows,
    required this.message,
  });
}

/// Complete output of a DBSCAN + AI congestion analysis run.
class TrafficAnalysisResult {
  final List<CongestionZone> zones;
  final RoadTrafficSummary summary;
  final int noisePoints;
  final int slowPointsEvaluated;

  const TrafficAnalysisResult({
    required this.zones,
    required this.summary,
    required this.noisePoints,
    required this.slowPointsEvaluated,
  });
}
