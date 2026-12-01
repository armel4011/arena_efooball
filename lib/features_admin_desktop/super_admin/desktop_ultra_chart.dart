import 'package:arena/core/theme/arena_theme.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:intl/intl.dart';

/// Courbe mensuelle en aire (valeur au survol).
class DeskTrendChart extends StatelessWidget {
  const DeskTrendChart({
    required this.values,
    required this.months,
    required this.color,
    required this.format,
    super.key,
  });

  final List<double> values;
  final List<DateTime> months;
  final Color color;
  final String Function(double) format;

  @override
  Widget build(BuildContext context) {
    final n = values.length;
    final maxY = values.fold<double>(1, (a, v) => v > a ? v : a) * 1.12;
    return LayoutBuilder(
      builder: (context, box) => _chart(n, maxY, box.maxWidth),
    );
  }

  Widget _chart(int n, double maxY, double width) {
    const hidden = AxisTitles();
    return LineChart(
      LineChartData(
        minY: 0,
        maxY: maxY,
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: maxY / 3,
          getDrawingHorizontalLine: (_) =>
              const FlLine(color: ArenaColors.border, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => ArenaColors.carbon2,
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem(format(s.y), ArenaText.mono),
            ],
          ),
        ),
        titlesData: FlTitlesData(
          leftTitles: hidden,
          rightTitles: hidden,
          topTitles: hidden,
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              // Au moins 38 px par mois, sinon un mois sur deux.
              interval: (n * 38 / width).ceilToDouble().clamp(1, 12),
              reservedSize: 24,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= n || i != v) return const SizedBox.shrink();
                return SideTitleWidget(
                  axisSide: meta.axisSide,
                  fitInside: SideTitleFitInsideData.fromTitleMeta(
                    meta,
                    distanceFromEdge: 0,
                  ),
                  child: Text(
                    DateFormat('MMM', 'fr').format(months[i]),
                    style: ArenaText.bodyMuted.copyWith(
                      fontSize: 10,
                      height: 1,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [
              for (var i = 0; i < n; i++) FlSpot(i.toDouble(), values[i]),
            ],
            color: color,
            barWidth: 2.5,
            dotData: FlDotData(
              getDotPainter: (_, __, ___, i) => FlDotCirclePainter(
                radius: i == n - 1 ? 4.5 : 2.5,
                color: i == n - 1 ? color : ArenaColors.carbon,
                strokeColor: color,
                strokeWidth: 1.5,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withValues(alpha: 0.42),
                  color.withValues(alpha: 0.06),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
