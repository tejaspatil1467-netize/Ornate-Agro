import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../../features/distribution/domain/repositories/distribution_repository.dart';
import '../../../../shared/domain/entities/distribution_entity.dart';

part 'dashboard_analytics_event.dart';
part 'dashboard_analytics_state.dart';

class DashboardAnalyticsBloc
    extends Bloc<DashboardAnalyticsEvent, DashboardAnalyticsState> {
  DashboardAnalyticsBloc(this._repository)
      : super(const DashboardAnalyticsState.initial()) {
    on<AnalyticsLoadRequested>(_onLoadRequested);
  }

  final DistributionRepository _repository;

  // ── In-memory cache ───────────────────────────────────────────────────────
  AnalyticsPeriod? _cachedPeriod;
  String? _cachedCrop;
  List<DistributionEntity>? _cachedDistributions;

  Future<void> _onLoadRequested(
    AnalyticsLoadRequested event,
    Emitter<DashboardAnalyticsState> emit,
  ) async {
    emit(const DashboardAnalyticsState.loading());
    try {
      final crop =
          (event.cropFilter == null || event.cropFilter!.isEmpty)
              ? null
              : event.cropFilter;

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final periodChanged = event.period != _cachedPeriod ||
          (event.cropFilter ?? '') != (_cachedCrop ?? '');

      List<DistributionEntity> distributions;

      if (!periodChanged && _cachedDistributions != null) {
        distributions = _cachedDistributions!;
      } else {
        final DateRange range = _periodToRange(event.period, today);
        distributions = await _repository.getDistributionsForDateRange(
          start: range.start,
          end: range.end,
          seedType: crop,
        );
        _cachedPeriod = event.period;
        _cachedCrop = event.cropFilter ?? '';
        _cachedDistributions = distributions;
      }

      final result = _buildDataPoints(event.period, today, distributions);
      emit(DashboardAnalyticsState.loaded(
        dataPoints: result.points,
        averagePerDay: result.avgPerDay,
        totalCalendarDays: result.calendarDays,
      ));
    } catch (e) {
      emit(DashboardAnalyticsState.failure('Failed to load analytics: $e'));
    }
  }

  // ── Date range helpers ────────────────────────────────────────────────────

  DateRange _periodToRange(AnalyticsPeriod period, DateTime today) {
    switch (period) {
      case AnalyticsPeriod.days7:
        return DateRange(
          start: today.subtract(const Duration(days: 6)),
          end: today.add(const Duration(hours: 23, minutes: 59, seconds: 59)),
        );
      case AnalyticsPeriod.days15:
        return DateRange(
          start: today.subtract(const Duration(days: 14)),
          end: today.add(const Duration(hours: 23, minutes: 59, seconds: 59)),
        );
      case AnalyticsPeriod.month1:
        return DateRange(
          start: today.subtract(const Duration(days: 29)),
          end: today.add(const Duration(hours: 23, minutes: 59, seconds: 59)),
        );
      case AnalyticsPeriod.months3:
        return DateRange(
          start: DateTime(today.year, today.month - 2, 1),
          end: today.add(const Duration(hours: 23, minutes: 59, seconds: 59)),
        );
      case AnalyticsPeriod.months6:
        return DateRange(
          start: DateTime(today.year, today.month - 5, 1),
          end: today.add(const Duration(hours: 23, minutes: 59, seconds: 59)),
        );
      case AnalyticsPeriod.year1:
        return DateRange(
          start: DateTime(today.year - 1, today.month + 1, 1),
          end: today.add(const Duration(hours: 23, minutes: 59, seconds: 59)),
        );
    }
  }

  // ── Build data points ─────────────────────────────────────────────────────

  _AnalyticsResult _buildDataPoints(
    AnalyticsPeriod period,
    DateTime today,
    List<DistributionEntity> distributions,
  ) {
    switch (period) {
      case AnalyticsPeriod.days7:
        return _buildDailyPoints(7, today, distributions);
      case AnalyticsPeriod.days15:
        return _buildDailyPoints(15, today, distributions);
      case AnalyticsPeriod.month1:
        return _buildDailyPoints(30, today, distributions);
      case AnalyticsPeriod.months3:
        return _buildMonthlyPoints(3, today, distributions);
      case AnalyticsPeriod.months6:
        return _buildMonthlyPoints(6, today, distributions);
      case AnalyticsPeriod.year1:
        return _buildMonthlyPoints(12, today, distributions);
    }
  }

  /// One data point per calendar day going back [days] days.
  /// Zero-distribution days still count in the denominator.
  _AnalyticsResult _buildDailyPoints(
    int days,
    DateTime today,
    List<DistributionEntity> distributions,
  ) {
    final dayFmt = DateFormat('dd/MM');
    final List<AnalyticsDataPoint> points = [];
    double totalQty = 0;

    for (int i = days - 1; i >= 0; i--) {
      final day = today.subtract(Duration(days: i));
      final dayEnd =
          day.add(const Duration(hours: 23, minutes: 59, seconds: 59));

      final qty = distributions
          .where((d) =>
              !d.distributionDate.isBefore(day) &&
              !d.distributionDate.isAfter(dayEnd))
          .fold<double>(0, (sum, d) => sum + d.quantityDistributed);

      totalQty += qty;
      points.add(AnalyticsDataPoint(label: dayFmt.format(day), totalQty: qty));
    }

    return _AnalyticsResult(
      points: points,
      avgPerDay: days == 0 ? 0 : totalQty / days,
      calendarDays: days,
    );
  }

  /// One data point per full month going back [months] months.
  _AnalyticsResult _buildMonthlyPoints(
    int months,
    DateTime today,
    List<DistributionEntity> distributions,
  ) {
    final monthFmt = DateFormat('MMM yy');
    final List<AnalyticsDataPoint> points = [];
    double totalQty = 0;
    int totalDays = 0;

    for (int i = months - 1; i >= 0; i--) {
      final monthStart = DateTime(today.year, today.month - i, 1);
      final monthEnd =
          DateTime(monthStart.year, monthStart.month + 1, 0, 23, 59, 59);

      final daysInMonth =
          DateTime(monthStart.year, monthStart.month + 1, 0).day;

      final qty = distributions
          .where((d) =>
              !d.distributionDate.isBefore(monthStart) &&
              !d.distributionDate.isAfter(monthEnd))
          .fold<double>(0, (sum, d) => sum + d.quantityDistributed);

      totalQty += qty;
      totalDays += daysInMonth;
      points.add(
          AnalyticsDataPoint(label: monthFmt.format(monthStart), totalQty: qty));
    }

    return _AnalyticsResult(
      points: points,
      avgPerDay: totalDays == 0 ? 0 : totalQty / totalDays,
      calendarDays: totalDays,
    );
  }
}

class DateRange {
  const DateRange({required this.start, required this.end});
  final DateTime start;
  final DateTime end;
}

class _AnalyticsResult {
  _AnalyticsResult({
    required this.points,
    required this.avgPerDay,
    required this.calendarDays,
  });
  final List<AnalyticsDataPoint> points;
  final double avgPerDay;
  final int calendarDays;
}
