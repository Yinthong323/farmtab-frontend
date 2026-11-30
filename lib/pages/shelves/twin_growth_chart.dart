import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../services/twin_mock_service.dart';
import 'growth_style.dart';

/// Growth chart for the Digital Twin page.
///
/// Shows measured canopy (dots), a dashed "today" line, the current
/// forecast (dashed S-curve with a harvest dot) and, optionally, the
/// amber what-if band between the fastest and slowest scenarios.
class TwinGrowthChart extends StatelessWidget {
  final TwinLayerState state;
  final TwinSimResult? result;

  const TwinGrowthChart({super.key, required this.state, this.result});

  static const Color _measuredColor = GrowthColors.blue;
  static const Color _forecastColor = GrowthColors.accentStrong;
  static const Color _whatIfColor = GrowthColors.amber;

  @override
  Widget build(BuildContext context) {
    final forecast = state.forecast;
    final sim = result;

    // Axis limits
    double lastDay = math.max(32, forecast.harvestDay);
    double topCanopy = forecast.harvestCanopy;
    for (final p in state.measured) {
      topCanopy = math.max(topCanopy, p.canopy);
    }
    if (sim != null) {
      lastDay = math.max(lastDay, sim.slowest.harvestDay);
      topCanopy = math.max(topCanopy, sim.canopyHigh);
    }
    final maxX = (lastDay / 4).ceil() * 4.0;
    final maxY = (topCanopy * 1.12).ceilToDouble();
    final yInterval = maxY > 6 ? 2.0 : 1.0;

    List<FlSpot> spots(List<TwinPoint> points) =>
        points.map((p) => FlSpot(p.day, p.canopy)).toList();

    FlSpot harvestSpot(TwinScenario s) => FlSpot(s.harvestDay, s.harvestCanopy);

    // Bar order matters: band first (underneath), current forecast on top.
    final bars = <LineChartBarData>[];
    final betweens = <BetweenBarsData>[];
    final tooltipBars = <int>{};

    // 0: measured dots
    tooltipBars.add(bars.length);
    bars.add(
      LineChartBarData(
        spots: spots(state.measured),
        color: Colors.transparent,
        barWidth: 1,
        dotData: FlDotData(
          show: true,
          getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
            radius: 3.6,
            color: _measuredColor,
            strokeWidth: 1.6,
            strokeColor: Colors.white,
          ),
        ),
      ),
    );

    if (sim != null) {
      final fastIndex = bars.length;
      bars.add(_thinLine(spots(sim.fastest.curve), _whatIfColor));
      final slowIndex = bars.length;
      bars.add(_thinLine(spots(sim.slowest.curve), _whatIfColor));
      betweens.add(
        BetweenBarsData(
          fromIndex: fastIndex,
          toIndex: slowIndex,
          color: _whatIfColor.withValues(alpha: 0.22),
        ),
      );
      tooltipBars.add(bars.length);
      bars.add(_harvestDot(harvestSpot(sim.fastest), _whatIfColor, 4.5));
      tooltipBars.add(bars.length);
      bars.add(_harvestDot(harvestSpot(sim.slowest), _whatIfColor, 4.5));
    }

    // Current forecast (dashed S-curve)
    bars.add(
      LineChartBarData(
        spots: spots(forecast.curve),
        isCurved: false,
        color: _forecastColor,
        barWidth: 2.6,
        dashArray: const [7, 5],
        dotData: const FlDotData(show: false),
      ),
    );

    // Current harvest point
    tooltipBars.add(bars.length);
    bars.add(_harvestDot(harvestSpot(forecast), _forecastColor, 6));

    return LineChart(
      LineChartData(
        minX: 1,
        maxX: maxX,
        minY: 0,
        maxY: maxY,
        lineBarsData: bars,
        betweenBarsData: betweens,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: yInterval,
          getDrawingHorizontalLine: (value) =>
              const FlLine(color: GrowthColors.line, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        extraLinesData: ExtraLinesData(
          verticalLines: [
            VerticalLine(
              x: state.today.toDouble(),
              color: GrowthColors.muted,
              strokeWidth: 1.4,
              dashArray: const [4, 4],
              label: VerticalLineLabel(
                show: true,
                alignment: Alignment.topLeft,
                padding: const EdgeInsets.only(right: 6, top: 2),
                style: GrowthStyle.text(
                  size: 11,
                  weight: FontWeight.w700,
                  color: GrowthColors.body,
                ),
                labelResolver: (_) => 'Today',
              ),
            ),
          ],
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            axisNameSize: 18,
            axisNameWidget: Text(
              'Canopy (× start)',
              style: GrowthStyle.text(
                size: 11,
                weight: FontWeight.w600,
                color: GrowthColors.muted,
              ),
            ),
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: yInterval,
              getTitlesWidget: (value, meta) => SideTitleWidget(
                meta: meta,
                child: Text(
                  '${value.toStringAsFixed(0)}×',
                  style: _axisStyle,
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            axisNameSize: 20,
            axisNameWidget: Text(
              'Days since transplant',
              style: GrowthStyle.text(
                size: 11,
                weight: FontWeight.w600,
                color: GrowthColors.muted,
              ),
            ),
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: 4,
              getTitlesWidget: (value, meta) {
                final day = value.round();
                final show = day == 1 || day % 4 == 0;
                return SideTitleWidget(
                  meta: meta,
                  child: Text(show ? '$day' : '', style: _axisStyle),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            fitInsideVertically: true,
            fitInsideHorizontally: true,
            getTooltipItems: (touched) => touched.map((spot) {
              if (!tooltipBars.contains(spot.barIndex)) return null;
              return LineTooltipItem(
                'Day ${spot.x.round()} · ${spot.y.toStringAsFixed(1)}×',
                GrowthStyle.text(
                  size: 12,
                  weight: FontWeight.w600,
                  color: Colors.white,
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  static TextStyle get _axisStyle => GrowthStyle.text(
    size: 11,
    weight: FontWeight.w500,
    color: GrowthColors.muted,
  );

  static LineChartBarData _thinLine(List<FlSpot> spots, Color color) {
    return LineChartBarData(
      spots: spots,
      color: color,
      barWidth: 1.6,
      dotData: const FlDotData(show: false),
    );
  }

  static LineChartBarData _harvestDot(FlSpot spot, Color color, double radius) {
    return LineChartBarData(
      spots: [spot],
      color: color,
      barWidth: 0.1,
      dotData: FlDotData(
        show: true,
        getDotPainter: (s, percent, bar, index) => FlDotCirclePainter(
          radius: radius,
          color: color,
          strokeWidth: 2.5,
          strokeColor: Colors.white,
        ),
      ),
    );
  }
}

/// Small legend under the chart.
class TwinChartLegend extends StatelessWidget {
  final bool showWhatIf;

  const TwinChartLegend({super.key, this.showWhatIf = false});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        _item(_dot(GrowthColors.blue), 'Measured'),
        _item(_dash(GrowthColors.accentStrong), 'Current forecast'),
        _item(_dot(GrowthColors.accentStrong), 'Harvest'),
        if (showWhatIf) _item(_band(), 'What-if range'),
      ],
    );
  }

  Widget _item(Widget marker, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        marker,
        const SizedBox(width: 6),
        Text(
          label,
          style: GrowthStyle.text(
            size: 11.5,
            weight: FontWeight.w500,
            color: GrowthColors.body,
          ),
        ),
      ],
    );
  }

  Widget _dot(Color color) => Container(
    width: 9,
    height: 9,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );

  Widget _dash(Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 7, height: 2.5, color: color),
      const SizedBox(width: 3),
      Container(width: 7, height: 2.5, color: color),
    ],
  );

  Widget _band() => Container(
    width: 18,
    height: 10,
    decoration: BoxDecoration(
      color: GrowthColors.amber.withValues(alpha: 0.25),
      border: Border.all(color: GrowthColors.amber, width: 1.2),
      borderRadius: BorderRadius.circular(3),
    ),
  );
}
