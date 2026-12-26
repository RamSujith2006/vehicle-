import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/traffic_models.dart';
import '../theme/vanet_theme.dart';

/// Colour-coded bar chart showing vehicle speed distribution across km/h bins.
class SpeedDistributionChart extends StatelessWidget {
  const SpeedDistributionChart({super.key, required this.buckets});

  final List<SpeedBucket> buckets;

  @override
  Widget build(BuildContext context) {
    if (buckets.isEmpty) {
      return const SizedBox(
        height: 120,
        child: Center(
          child: Text(
            'Load GPS data to view speed distribution.',
            style: TextStyle(fontSize: 13, color: VanetColors.textMuted),
          ),
        ),
      );
    }

    final maxCount = buckets.fold<int>(1, (m, b) => math.max(m, b.count));

    return SizedBox(
      height: 148,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: buckets.map((b) {
          final ratio = (b.count / maxCount).clamp(0.04, 1.0);
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    '${b.count}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: VanetColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Flexible(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: ratio,
                        widthFactor: 0.78,
                        child: Container(
                          decoration: BoxDecoration(
                            color: b.color,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    b.label,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: VanetColors.textMuted,
                    ),
                  ),
                  const Text(
                    'km/h',
                    style: TextStyle(
                      fontSize: 9,
                      color: VanetColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Smooth line/area chart showing average speed & congestion trend over time.
class TrafficTrendChart extends StatelessWidget {
  const TrafficTrendChart({super.key, required this.points});

  final List<TrafficTrendPoint> points;

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) {
      return const SizedBox(
        height: 120,
        child: Center(
          child: Text(
            'Need multiple timestamps to render trend curve.',
            style: TextStyle(fontSize: 13, color: VanetColors.textMuted),
          ),
        ),
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 130,
          width: double.infinity,
          child: CustomPaint(
            painter: _TrendPainter(points),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              points.first.label,
              style: const TextStyle(fontSize: 10.5, color: VanetColors.textMuted),
            ),
            if (points.length > 2)
              Text(
                points[points.length ~/ 2].label,
                style:
                    const TextStyle(fontSize: 10.5, color: VanetColors.textMuted),
              ),
            Text(
              points.last.label,
              style: const TextStyle(fontSize: 10.5, color: VanetColors.textMuted),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _LegendDot(color: VanetColors.primaryBlue, label: 'Avg Speed (km/h)'),
            SizedBox(width: 16),
            _LegendDot(color: VanetColors.alertRed, label: 'Congestion Index (%)'),
          ],
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: VanetColors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.points);

  final List<TrafficTrendPoint> points;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..strokeWidth = 1;

    for (var i = 0; i <= 3; i++) {
      final y = (size.height - 14) * (i / 3.0) + 6;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final maxSpeed = math.max(
      55.0,
      points.fold<double>(0, (m, p) => math.max(m, p.avgSpeedKmh)),
    );

    final speedPath = Path();
    final speedArea = Path();
    final congPath = Path();

    for (var i = 0; i < points.length; i++) {
      final x = size.width * (i / (points.length - 1));
      final p = points[i];
      final ySpeed = (size.height - 14) * (1.0 - (p.avgSpeedKmh / maxSpeed)) + 6;
      final yCong =
          (size.height - 14) * (1.0 - p.congestionIndex.clamp(0.0, 1.0)) + 6;

      if (i == 0) {
        speedPath.moveTo(x, ySpeed);
        speedArea.moveTo(x, size.height - 8);
        speedArea.lineTo(x, ySpeed);
        congPath.moveTo(x, yCong);
      } else {
        speedPath.lineTo(x, ySpeed);
        speedArea.lineTo(x, ySpeed);
        congPath.lineTo(x, yCong);
      }

      if (i == points.length - 1) {
        speedArea.lineTo(x, size.height - 8);
        speedArea.close();
      }
    }

    canvas.drawPath(
      speedArea,
      Paint()
        ..color = VanetColors.primaryBlue.withValues(alpha: 0.12)
        ..style = PaintingStyle.fill,
    );

    canvas.drawPath(
      speedPath,
      Paint()
        ..color = VanetColors.primaryBlue
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    canvas.drawPath(
      congPath,
      Paint()
        ..color = VanetColors.alertRed
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final dotPaintBlue = Paint()..color = VanetColors.primaryBlue;
    final dotPaintRed = Paint()..color = VanetColors.alertRed;
    final whiteRing = Paint()..color = Colors.white;

    for (var i = 0; i < points.length; i++) {
      final x = size.width * (i / (points.length - 1));
      final p = points[i];
      final ySpeed = (size.height - 14) * (1.0 - (p.avgSpeedKmh / maxSpeed)) + 6;
      final yCong =
          (size.height - 14) * (1.0 - p.congestionIndex.clamp(0.0, 1.0)) + 6;
      canvas.drawCircle(Offset(x, ySpeed), 4.0, whiteRing);
      canvas.drawCircle(Offset(x, ySpeed), 2.8, dotPaintBlue);
      canvas.drawCircle(Offset(x, yCong), 3.6, whiteRing);
      canvas.drawCircle(Offset(x, yCong), 2.4, dotPaintRed);
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) =>
      oldDelegate.points != points;
}
