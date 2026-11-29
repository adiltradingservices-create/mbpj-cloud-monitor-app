import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_gauges/gauges.dart';

class TelemetryGaugeWidget extends StatelessWidget {
  final String label;
  final double value;
  final double limit;
  final double maxScale;
  final String unit;
  final bool isOnline;

  const TelemetryGaugeWidget({
    super.key,
    required this.label,
    required this.value,
    required this.limit,
    required this.maxScale,
    required this.unit,
    required this.isOnline,
  });

  @override
  Widget build(BuildContext context) {
    final bool exceeded = value > limit;
    final Color statusColor = !isOnline
        ? Colors.grey
        : (exceeded ? const Color(0xFFEF4444) : const Color(0xFF10B981));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: exceeded && isOnline ? Colors.redAccent.withValues(alpha: 0.6) : Colors.white10,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: statusColor.withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: isOnline ? const Color(0xFF10B981) : Colors.redAccent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, letterSpacing: 0.3),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  !isOnline ? 'OFFLINE' : (exceeded ? 'EXCEEDED' : 'NORMAL'),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 195,
            child: SfRadialGauge(
              axes: <RadialAxis>[
                RadialAxis(
                  minimum: 0,
                  maximum: maxScale,
                  startAngle: 140,
                  endAngle: 40,
                  showLabels: true,
                  labelOffset: 12,
                  axisLabelStyle: const GaugeTextStyle(color: Colors.white38, fontSize: 10),
                  majorTickStyle: const MajorTickStyle(length: 6, thickness: 1.5, color: Colors.white24),
                  minorTicksPerInterval: 2,
                  minorTickStyle: const MinorTickStyle(length: 3, color: Colors.white12),
                  axisLineStyle: const AxisLineStyle(
                    thickness: 0.16,
                    cornerStyle: CornerStyle.bothCurve,
                    thicknessUnit: GaugeSizeUnit.factor,
                    color: Color(0xFF334155),
                  ),
                  pointers: <GaugePointer>[
                    RangePointer(
                      value: value.clamp(0, maxScale),
                      width: 0.16,
                      cornerStyle: CornerStyle.bothCurve,
                      sizeUnit: GaugeSizeUnit.factor,
                      gradient: SweepGradient(
                        colors: exceeded
                            ? [const Color(0xFFF59E0B), const Color(0xFFEF4444)]
                            : [const Color(0xFF06B6D4), const Color(0xFF10B981)],
                      ),
                      enableAnimation: true,
                      animationDuration: 300,
                    ),
                    MarkerPointer(
                      value: limit.clamp(0, maxScale),
                      markerType: MarkerType.diamond,
                      color: Colors.amberAccent,
                      markerHeight: 14,
                      markerWidth: 14,
                    ),
                  ],
                  annotations: <GaugeAnnotation>[
                    GaugeAnnotation(
                      widget: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            value.toStringAsFixed(1),
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              color: statusColor,
                            ),
                          ),
                          Text(
                            unit,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white70),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'MBPJ Limit: ${limit.toStringAsFixed(1)} $unit',
                            style: const TextStyle(fontSize: 10, color: Colors.amberAccent),
                          ),
                        ],
                      ),
                      angle: 90,
                      positionFactor: 0.05,
                    )
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}