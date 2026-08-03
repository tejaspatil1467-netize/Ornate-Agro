import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/routes/app_router.dart';
import '../../../../shared/domain/entities/distribution_entity.dart';
import '../../../distribution/presentation/bloc/distribution_bloc.dart';

/// Dashboard Notification Center — Action Needed panel.
/// Two detailed notification banners that navigate directly to the
/// Yield Return Tracking module with the correct tab pre-selected.
/// Reuses already-loaded DistributionBloc state — zero extra Firestore reads.
class NotificationPanel extends StatelessWidget {
  const NotificationPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DistributionBloc, DistributionState>(
      builder: (context, state) {
        final distributions = state.distributions ?? [];
        final now = DateTime.now();

        // Overdue: outstandingQty > 0 AND now >= expectedReturnDate + 10 days
        final overdueCount = distributions.where((d) {
          if (d.outstandingQuantity <= 0) return false;
          final threshold =
              d.expectedYieldDueDate.add(const Duration(days: 10));
          return now.isAfter(threshold) || now.isAtSameMomentAs(threshold);
        }).length;

        // Reminder: outstandingQty > 0 AND dueDate <= now < dueDate + 10 days
        final reminderCount = distributions.where((d) {
          if (d.outstandingQuantity <= 0) return false;
          final dueDate = d.expectedYieldDueDate;
          final gracePeriodEnd = dueDate.add(const Duration(days: 10));
          final isAfterOrOnDue =
              now.isAfter(dueDate) || now.isAtSameMomentAs(dueDate);
          final isBeforeGraceEnd = now.isBefore(gracePeriodEnd);
          return isAfterOrOnDue && isBeforeGraceEnd;
        }).length;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Action Needed',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            _AlertBanner(
              title: '$overdueCount Overdue Yield Returns',
              subtitle:
                  'Grace period expired. Immediate action required.',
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
                  'In 10-day grace period. Expected return date reached.',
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
