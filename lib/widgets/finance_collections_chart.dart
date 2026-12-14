import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_status_colors.dart';
import '../core/finance_stats.dart';
import '../core/helpers.dart';

/// Six-month chart comparing cash received with verified rent coverage.
class FinanceCollectionsChart extends StatelessWidget {
  const FinanceCollectionsChart({
    super.key,
    required this.history,
    this.seriesLabel = 'Cash received',
    this.barColor,
    this.secondaryHistory,
    this.secondaryLabel = 'Rent coverage',
    this.secondaryColor,
  });

  final List<FinanceMonthTotal> history;

  /// Optional second series drawn beside the primary bars for comparison.
  final List<FinanceMonthTotal>? secondaryHistory;
  final String secondaryLabel;
  final Color? secondaryColor;

  /// Series name used in the visible legend and interactive tooltip.
  final String seriesLabel;
  final Color? barColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final darkMode = scheme.brightness == Brightness.dark;
    final color =
        barColor ??
        (darkMode ? AppStatusColors.cashDark : AppStatusColors.cashLight);
    final secondary =
        secondaryColor ??
        (darkMode
            ? AppStatusColors.coverageDark
            : AppStatusColors.coverageLight);
    final secondaryHistory = this.secondaryHistory;
    var largest = history.fold<double>(
      0,
      (value, point) => point.amount > value ? point.amount : value,
    );
    if (secondaryHistory != null) {
      largest = secondaryHistory.fold<double>(
        largest,
        (value, point) => point.amount > value ? point.amount : value,
      );
    }
    final maxY = largest <= 0 ? 1.0 : largest * 1.25;
    final interval = maxY / 3;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          key: const Key('finance-chart-legend'),
          spacing: 18,
          runSpacing: 8,
          children: <Widget>[
            _ChartLegendItem(
              key: const Key('finance-chart-legend-primary'),
              color: color,
              label: seriesLabel,
            ),
            if (secondaryHistory != null)
              _ChartLegendItem(
                key: const Key('finance-chart-legend-secondary'),
                color: secondary,
                label: secondaryLabel,
              ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 230,
          child: BarChart(
            BarChartData(
              minY: 0,
              maxY: maxY,
              alignment: BarChartAlignment.spaceAround,
              barGroups: <BarChartGroupData>[
                for (var index = 0; index < history.length; index++)
                  BarChartGroupData(
                    x: index,
                    barRods: <BarChartRodData>[
                      BarChartRodData(
                        toY: history[index].amount,
                        width: secondaryHistory == null ? 20 : 12,
                        color: color,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: maxY,
                          color: color.withValues(alpha: 0.08),
                        ),
                      ),
                      if (secondaryHistory != null)
                        BarChartRodData(
                          toY: index < secondaryHistory.length
                              ? secondaryHistory[index].amount
                              : 0,
                          width: 12,
                          color: secondary,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                        ),
                    ],
                  ),
              ],
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: interval,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                  strokeWidth: 1,
                ),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 52,
                    interval: interval,
                    getTitlesWidget: (value, meta) {
                      if (value <= 0) return const SizedBox.shrink();
                      return Text(
                        AppHelpers.formatCompactCurrency(value),
                        style: textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 26,
                    interval: 1,
                    getTitlesWidget: (value, meta) {
                      final index = value.toInt();
                      if (index < 0 || index >= history.length) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          AppHelpers.formatShortMonth(history[index].month),
                          style: textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                enabled: true,
                handleBuiltInTouches: true,
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => scheme.inverseSurface,
                  maxContentWidth: 180,
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                    final month = history[group.x].month;
                    final label = rodIndex == 1 ? secondaryLabel : seriesLabel;
                    return BarTooltipItem(
                      '${AppHelpers.formatMonth(month)}\n'
                      '$label: ${AppHelpers.formatCurrency(rod.toY)}',
                      TextStyle(
                        color: scheme.onInverseSurface,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ChartLegendItem extends StatelessWidget {
  const _ChartLegendItem({super.key, required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
          child: const SizedBox(width: 12, height: 12),
        ),
        const SizedBox(width: 7),
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
