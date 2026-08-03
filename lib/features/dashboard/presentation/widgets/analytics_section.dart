import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../bloc/dashboard_analytics_bloc.dart';
import '../../../crop_config/presentation/bloc/crop_type_bloc.dart';

/// Analytics section — inserted below Farmer Classification card.
/// Displays an animated Line Chart of average seed distribution.
class AnalyticsSection extends StatefulWidget {
  const AnalyticsSection({super.key});

  @override
  State<AnalyticsSection> createState() => _AnalyticsSectionState();
}

class _AnalyticsSectionState extends State<AnalyticsSection> {
  AnalyticsPeriod _period = AnalyticsPeriod.days7;
  String? _cropFilter; // null = All Crops

  static const _periodLabels = {
    AnalyticsPeriod.days7: '7D',
    AnalyticsPeriod.days15: '15D',
    AnalyticsPeriod.month1: '1M',
    AnalyticsPeriod.months3: '3M',
    AnalyticsPeriod.months6: '6M',
    AnalyticsPeriod.year1: '1Y',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    context.read<DashboardAnalyticsBloc>().add(
          AnalyticsLoadRequested(period: _period, cropFilter: _cropFilter),
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Section title ────────────────────────────────────────────
            Text('Average Seed Distribution',
                style: theme.textTheme.titleLarge),
            const SizedBox(height: 2),
            Text('Distribution Trend Analysis',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colorScheme.onSurfaceVariant)),
            const Divider(height: 24),

            // ── Crop filter ──────────────────────────────────────────────
            _buildCropFilter(theme),
            const SizedBox(height: 12),

            // ── Time period selector ─────────────────────────────────────
            _buildPeriodSelector(theme, colorScheme),
            const Divider(height: 24),

            // ── Chart ────────────────────────────────────────────────────
            BlocBuilder<DashboardAnalyticsBloc, DashboardAnalyticsState>(
              builder: (context, state) {
                if (state.status == DashboardAnalyticsStatus.loading ||
                    state.status == DashboardAnalyticsStatus.initial) {
                  return const SizedBox(
                    height: 200,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (state.status == DashboardAnalyticsStatus.failure) {
                  return SizedBox(
                    height: 200,
                    child: Center(
                      child: Text(
                        state.errorMessage ?? 'Error loading data',
                        style: TextStyle(color: colorScheme.error),
                      ),
                    ),
                  );
                }
                final hasData = state.dataPoints
                    .any((p) => p.totalQty > 0);
                if (!hasData) {
                  return const SizedBox(
                    height: 200,
                    child: Center(
                      child: Text('No Distribution Data Available'),
                    ),
                  );
                }
                return Column(
                  children: [
                    _buildLineChart(state, colorScheme),
                    const Divider(height: 24),
                    _buildAverageBanner(state, theme, colorScheme),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  // ── Crop filter dropdown ──────────────────────────────────────────────────

  Widget _buildCropFilter(ThemeData theme) {
    return BlocBuilder<CropTypeBloc, CropTypeState>(
      builder: (context, state) {
        final crops = state.cropTypes ?? [];
        return DropdownButtonFormField<String?>(
          value: _cropFilter,
          decoration: const InputDecoration(
            labelText: 'Crop Filter',
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem<String?>(
                value: null, child: Text('All Crops')),
            ...crops.map((c) =>
                DropdownMenuItem<String?>(value: c.name, child: Text(c.name))),
          ],
          onChanged: (v) {
            setState(() => _cropFilter = v);
            _load();
          },
        );
      },
    );
  }

  // ── Period selector ───────────────────────────────────────────────────────

  Widget _buildPeriodSelector(ThemeData theme, ColorScheme colorScheme) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: AnalyticsPeriod.values.map((p) {
          final selected = p == _period;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(_periodLabels[p] ?? p.name),
              selected: selected,
              onSelected: (_) {
                if (!selected) {
                  setState(() => _period = p);
                  _load();
                }
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── Line chart ────────────────────────────────────────────────────────────

  Widget _buildLineChart(
      DashboardAnalyticsState state, ColorScheme colorScheme) {
    final points = state.dataPoints;
    if (points.isEmpty) return const SizedBox.shrink();

    final maxY = points
        .map((p) => p.totalQty)
        .fold<double>(0, (a, b) => a > b ? a : b);
    final yMax = maxY == 0 ? 10.0 : maxY * 1.2;

    return SizedBox(
      height: 220,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: yMax,
          clipData: const FlClipData.all(),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) => FlLine(
              color: colorScheme.outline.withValues(alpha: 0.15),
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            rightTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 28,
                interval: 1,
                getTitlesWidget: (value, meta) {
                  final idx = value.toInt();
                  if (idx < 0 || idx >= points.length) {
                    return const SizedBox.shrink();
                  }
                  // Thin out labels for many points
                  final step = points.length > 10 ? (points.length ~/ 6) : 1;
                  if (idx % step != 0 && idx != points.length - 1) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      points[idx].label,
                      style: const TextStyle(fontSize: 9),
                    ),
                  );
                },
              ),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                getTitlesWidget: (value, meta) {
                  if (value == meta.max) return const SizedBox.shrink();
                  return Text(
                    value.toStringAsFixed(0),
                    style: const TextStyle(fontSize: 10),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipItems: (spots) => spots.map((s) {
                final label = points[s.x.toInt()].label;
                return LineTooltipItem(
                  '$label\n${s.y.toStringAsFixed(1)} kg',
                  const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold),
                );
              }).toList(),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: List.generate(
                points.length,
                (i) => FlSpot(i.toDouble(), points[i].totalQty),
              ),
              isCurved: true,
              curveSmoothness: 0.35,
              color: colorScheme.primary,
              barWidth: 2.5,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: true,
                getDotPainter: (spot, _, __, ___) => FlDotCirclePainter(
                  radius: 4,
                  color: colorScheme.primary,
                  strokeColor: colorScheme.surface,
                  strokeWidth: 2,
                ),
              ),
              belowBarData: BarAreaData(
                show: true,
                color: colorScheme.primary.withValues(alpha: 0.08),
              ),
            ),
          ],
        ),
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      ),
    );
  }

  // ── Average banner ────────────────────────────────────────────────────────

  Widget _buildAverageBanner(
    DashboardAnalyticsState state,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    return Column(
      children: [
        Text('Average Seed Distribution',
            style: theme.textTheme.titleSmall
                ?.copyWith(color: colorScheme.onSurfaceVariant)),
        const SizedBox(height: 4),
        Text(
          '${state.averagePerDay.toStringAsFixed(2)} kg/day',
          style: theme.textTheme.headlineSmall?.copyWith(
            color: colorScheme.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
