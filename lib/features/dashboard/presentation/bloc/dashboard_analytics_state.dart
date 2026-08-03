part of 'dashboard_analytics_bloc.dart';

enum DashboardAnalyticsStatus { initial, loading, loaded, failure }

/// A single data point in the line chart.
class AnalyticsDataPoint {
  const AnalyticsDataPoint({required this.label, required this.totalQty});

  /// X-axis label (e.g. "Mon", "Week 1", "Jun 25").
  final String label;

  /// Total quantity distributed for this bucket.
  final double totalQty;
}

class DashboardAnalyticsState {
  const DashboardAnalyticsState._({
    required this.status,
    this.dataPoints = const [],
    this.averagePerDay = 0.0,
    this.totalCalendarDays = 0,
    this.errorMessage,
  });

  const DashboardAnalyticsState.initial()
      : this._(status: DashboardAnalyticsStatus.initial);

  const DashboardAnalyticsState.loading()
      : this._(status: DashboardAnalyticsStatus.loading);

  DashboardAnalyticsState.loaded({
    required List<AnalyticsDataPoint> dataPoints,
    required double averagePerDay,
    required int totalCalendarDays,
  }) : this._(
          status: DashboardAnalyticsStatus.loaded,
          dataPoints: dataPoints,
          averagePerDay: averagePerDay,
          totalCalendarDays: totalCalendarDays,
        );

  DashboardAnalyticsState.failure(String msg)
      : this._(status: DashboardAnalyticsStatus.failure, errorMessage: msg);

  final DashboardAnalyticsStatus status;
  final List<AnalyticsDataPoint> dataPoints;

  /// Average = totalDistributed / totalCalendarDays — zero-days count.
  final double averagePerDay;
  final int totalCalendarDays;
  final String? errorMessage;

  bool get isEmpty =>
      status == DashboardAnalyticsStatus.loaded && dataPoints.isEmpty;
}
