import '../models/vanet_data.dart';

class ThreatPredictionService {
  static const double highThreatThreshold = 0.4;

  ThreatLevel predictThreatLevel({
    required double trustScore,
    required int recentFailures,
    required int anomalousPackets,
    required bool suspiciousActivity,
  }) {
    double threatScore = 0.0;

    threatScore += (1.0 - trustScore) * 0.5;

    threatScore += (recentFailures / 10.0).clamp(0.0, 0.3);

    threatScore += (anomalousPackets / 20.0).clamp(0.0, 0.2);

    if (suspiciousActivity) {
      threatScore += 0.3;
    }

    return threatScore >= highThreatThreshold 
        ? ThreatLevel.high 
        : ThreatLevel.low;
  }

  ThreatAssessment assessThreat({
    required ThreatLevel level,
    required List<String> indicators,
  }) {
    return ThreatAssessment(
      level: level,
      indicators: indicators,
      confidence: _calculateConfidence(level, indicators.length),
      timestamp: DateTime.now(),
    );
  }

  double _calculateConfidence(ThreatLevel level, int indicatorCount) {
    double baseConfidence = level == ThreatLevel.high ? 0.7 : 0.6;
    double indicatorBonus = (indicatorCount / 5.0).clamp(0.0, 0.3);
    return (baseConfidence + indicatorBonus).clamp(0.0, 1.0);
  }

  List<String> detectThreatIndicators({
    required int packetLossRate,
    required bool irregularTiming,
    required bool unexpectedRoute,
    required bool malformedData,
  }) {
    final indicators = <String>[];

    if (packetLossRate > 10) {
      indicators.add('High packet loss rate: $packetLossRate%');
    }

    if (irregularTiming) {
      indicators.add('Irregular message timing detected');
    }

    if (unexpectedRoute) {
      indicators.add('Unexpected routing pattern');
    }

    if (malformedData) {
      indicators.add('Malformed data packets detected');
    }

    return indicators;
  }
}

class ThreatAssessment {
  final ThreatLevel level;
  final List<String> indicators;
  final double confidence;
  final DateTime timestamp;

  ThreatAssessment({
    required this.level,
    required this.indicators,
    required this.confidence,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() {
    return {
      'level': level.name,
      'indicators': indicators,
      'confidence': confidence,
      'timestamp': timestamp.toIso8601String(),
    };
  }
}
