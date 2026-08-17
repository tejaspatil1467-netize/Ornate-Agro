/// App-wide constants (Req 5, 6, 9).
abstract final class AppConstants {
  static const int sessionTimeoutMinutes = 30;
  static const int contactWarningDays = 20;
  static const int contactEscalationDays = 30;
  static const int yieldDueApproachDays = 7;

  /// Days after Expected Return Date before a distribution becomes Overdue.
  /// Reminder window: [0, overdueThresholdDays). Overdue: >= overdueThresholdDays.
  static const int overdueThresholdDays = 14;

  /// Days after Expected Return Date before the farmer is auto-blacklisted.
  /// Farmer is blacklisted when outstandingQty > 0 AND daysSinceDue >= 20.
  static const int blacklistThresholdDays = 20;
}
