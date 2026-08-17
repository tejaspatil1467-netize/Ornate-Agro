import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';
import '../../../../core/routes/app_router.dart';
import '../../../../core/services/demo_clock.dart';
import '../../../../core/utils/distribution_stage_helper.dart';
import '../../../distribution/presentation/bloc/distribution_bloc.dart';
import '../../../farmers/presentation/bloc/farmer_bloc.dart';

/// Dashboard Notification Center — Action Needed panel.
/// Two detailed notification banners that navigate directly to the
/// Yield Return Tracking module with the correct tab pre-selected.
/// Reuses already-loaded DistributionBloc state — zero extra Firestore reads.
///
/// Stage calculation uses the shared [calcStage] helper — the same logic
/// used by the Yield Return Tracking page. No duplication.
class NotificationPanel extends StatelessWidget {
  const NotificationPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DistributionBloc, DistributionState>(
      builder: (context, distState) {
        return BlocBuilder<FarmerBloc, FarmerState>(
          builder: (context, farmerState) {
            final distributions = distState.distributions ?? [];
            final farmers = farmerState.farmers ?? [];
            final now = context.read<DemoClock>().now();

            // Build a fast farmerId → name lookup
            final farmerNameMap = {
              for (final f in farmers) f.id: f.fullName,
            };
            String farmerName(String id) => farmerNameMap[id] ?? id;

            // ── Single source of truth: calcStage ──────────────────────────
            int overdueCount = 0;
            int reminderCount = 0;

            for (final d in distributions) {
              final stage = calcStage(d, now);
              if (stage == DistributionStage.actionNeeded) overdueCount++;
              if (stage == DistributionStage.reminder) reminderCount++;
            }

            // ── Temporary debug logging ────────────────────────────────────
            debugLogStages(
              distributions: distributions,
              now: now,
              farmerName: farmerName,
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Action Needed',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
                _AlertBanner(
                  title: '$overdueCount Overdue Yield Returns',
                  subtitle:
                      'Grace period expired (14+ days). Immediate action required.',
                  icon: Icons.error_outline,
                  color: Colors.red,
                  // Tab 0 = Action Needed in YieldTrackingPage
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRouter.yieldTracking,
                    arguments: 0,
                  ),
                ),
                const SizedBox(height: 12),
                _AlertBanner(
                  title: '$reminderCount Reminder Yield Returns',
                  subtitle:
                      'Expected return date reached. Return due within 14 days.',
                  icon: Icons.schedule,
                  color: Colors.orange,
                  // Tab 1 = Reminder in YieldTrackingPage
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRouter.yieldTracking,
                    arguments: 1,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Detail notification banner — reused from dashboard_page.dart design.
class _AlertBanner extends StatelessWidget {
  const _AlertBanner({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: color,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(subtitle,
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: color),
          ],
        ),
      ),
    );
  }
}
