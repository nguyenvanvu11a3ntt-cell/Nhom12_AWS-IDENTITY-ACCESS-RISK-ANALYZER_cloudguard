import 'package:material_ui/material_ui.dart';
import '../theme/app_colors.dart';

class RiskDistributionChartCard extends StatelessWidget {
  final int total;
  final int criticalCount;
  final int highCount;
  final int mediumCount;
  final int lowCount;

  const RiskDistributionChartCard({
    super.key,
    required this.total,
    required this.criticalCount,
    required this.highCount,
    required this.mediumCount,
    required this.lowCount,
  });

  @override
  Widget build(BuildContext context) {
    final segments = [
      _DistributionSegment('CRITICAL', criticalCount, riskLevelColor('CRITICAL')),
      _DistributionSegment('HIGH', highCount, riskLevelColor('HIGH')),
      _DistributionSegment('MEDIUM', mediumCount, riskLevelColor('MEDIUM')),
      _DistributionSegment('LOW', lowCount, riskLevelColor('LOW')),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE9EEF5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 116,
                height: 116,
                child: CustomPaint(
                  painter: _RiskDonutPainter(
                    total: total,
                    segments: segments,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$total',
                          style: const TextStyle(
                            color: navy,
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                          ),
                        ),
                        const Text(
                          'Users',
                          style: TextStyle(color: muted, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: segments.map((seg) {
                    final pct =
                    total == 0 ? 0 : ((seg.count / total) * 100).round();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: seg.color,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    seg.label,
                                    style: const TextStyle(
                                      color: navy,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                '${seg.count} ($pct%)',
                                style: TextStyle(
                                  color: seg.color,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: total == 0 ? 0 : seg.count / total,
                              minHeight: 6,
                              backgroundColor: const Color(0xFFF1F5F9),
                              color: seg.color,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DistributionSegment {
  final String label;
  final int count;
  final Color color;

  const _DistributionSegment(this.label, this.count, this.color);
}

class _RiskDonutPainter extends CustomPainter {
  final int total;
  final List<_DistributionSegment> segments;

  const _RiskDonutPainter({
    required this.total,
    required this.segments,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 14.0;
    final rect = Offset.zero & size;
    final insetRect = rect.deflate(strokeWidth / 2);

    final bgPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawArc(insetRect, 0, 6.2831853, false, bgPaint);

    if (total <= 0) return;

    var startAngle = -1.5707963;
    for (final seg in segments) {
      if (seg.count <= 0) continue;
      final sweep = (seg.count / total) * 6.2831853;
      final paint = Paint()
        ..color = seg.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(insetRect, startAngle, sweep, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _RiskDonutPainter oldDelegate) {
    if (oldDelegate.total != total) return true;
    if (oldDelegate.segments.length != segments.length) return true;
    for (var i = 0; i < segments.length; i++) {
      if (oldDelegate.segments[i].count != segments[i].count ||
          oldDelegate.segments[i].color != segments[i].color) {
        return true;
      }
    }
    return false;
  }
}