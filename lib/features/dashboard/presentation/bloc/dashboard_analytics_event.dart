part of 'dashboard_analytics_bloc.dart';

/// The time window for analytics queries.
enum AnalyticsPeriod {
  days7,   // Last 7 calendar days   — 7D
  days15,  // Last 15 calendar days  — 15D
  month1,  // Last 1 month           — 1M
  months3, // Last 3 months          — 3M
  months6, // Last 6 months          — 6M
  year1,   // Last 12 months         — 1Y
}

abstract class DashboardAnalyticsEvent {}

/// Load or reload analytics for a given period / crop.
class AnalyticsLoadRequested extends DashboardAnalyticsEvent {
  AnalyticsLoadRequested({
    required this.period,
    this.cropFilter, // null or ''  = All Crops
  });
  final AnalyticsPeriod period;
  final String? cropFilter;
}
