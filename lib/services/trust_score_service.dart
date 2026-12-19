import 'package:flutter/material.dart';

class TrustScoreService {
  static const double baseTrustScore = 0.5;
  static const double maxTrustScore = 1.0;
  static const double minTrustScore = 0.0;

  double calculateTrustScore({
    required int successfulMessages,
    required int failedMessages,
    required int dataPackets,
    required bool isKnownVehicle,
    required double reputationScore,
  }) {
    double score = baseTrustScore;

    final totalMessages = successfulMessages + failedMessages;
    if (totalMessages > 0) {
      final successRate = successfulMessages / totalMessages;
      score += (successRate - 0.5) * 0.3;
    }

    final packetFactor = (dataPackets / 100).clamp(0.0, 1.0);
    score += packetFactor * 0.15;

    if (isKnownVehicle) {
      score += 0.1;
    }

    score += (reputationScore - 0.5) * 0.2;

    return score.clamp(minTrustScore, maxTrustScore);
  }

  double updateTrustScore(double currentScore, {
    required bool messageSuccess,
    required double weight,
  }) {
    final adjustment = messageSuccess ? weight : -weight;
    return (currentScore + adjustment).clamp(minTrustScore, maxTrustScore);
  }

  TrustLevel getTrustLevel(double score) {
    if (score >= 0.8) return TrustLevel.veryHigh;
    if (score >= 0.6) return TrustLevel.high;
    if (score >= 0.4) return TrustLevel.medium;
    if (score >= 0.2) return TrustLevel.low;
    return TrustLevel.veryLow;
  }
}

enum TrustLevel {
  veryLow,
  low,
  medium,
  high,
  veryHigh,
}

extension TrustLevelExtension on TrustLevel {
  String get displayName {
    switch (this) {
      case TrustLevel.veryLow: return 'Very Low';
      case TrustLevel.low: return 'Low';
      case TrustLevel.medium: return 'Medium';
      case TrustLevel.high: return 'High';
      case TrustLevel.veryHigh: return 'Very High';
    }
  }

  Color get color {
    switch (this) {
      case TrustLevel.veryLow: return const Color(0xFFD32F2F);
      case TrustLevel.low: return const Color(0xFFF57C00);
      case TrustLevel.medium: return const Color(0xFFFBC02D);
      case TrustLevel.high: return const Color(0xFF388E3C);
      case TrustLevel.veryHigh: return const Color(0xFF1976D2);
    }
  }
}
