import 'package:material_ui/material_ui.dart';

import '../core/app_status_colors.dart';
import '../core/helpers.dart';
import '../core/tenant_rental.dart';
import '../models/review.dart';

/// Five-star display with optional half-star precision.
class StarRating extends StatelessWidget {
  const StarRating({
    super.key,
    required this.value,
    this.size = 18,
    this.color,
  });

  final double value;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final starColor = color ?? AppStatusColors.warmAccent;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var index = 1; index <= 5; index++)
          Icon(
            value >= index
                ? Icons.star_rounded
                : value >= index - 0.5
                ? Icons.star_half_rounded
                : Icons.star_outline_rounded,
            size: size,
            color: starColor,
          ),
      ],
    );
  }
}

/// Average, count, and star distribution for a house or room.
class RatingSummaryView extends StatelessWidget {
  const RatingSummaryView({
    super.key,
    required this.summary,
    this.compact = false,
  });

  final RatingSummary summary;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    if (!summary.hasReviews) {
      return Text(
        'No reviews yet. Reviews come from tenants after a completed rental.',
        style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              summary.average.toStringAsFixed(1),
              style: textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            StarRating(value: summary.average, size: compact ? 16 : 18),
            const SizedBox(height: 4),
            Text(
              '${summary.count} ${summary.count == 1 ? 'review' : 'reviews'}',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        if (!compact) ...[
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              children: <Widget>[
                for (var star = 5; star >= 1; star--)
                  _DistributionRow(
                    star: star,
                    count: summary.distribution[star] ?? 0,
                    total: summary.count,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _DistributionRow extends StatelessWidget {
  const _DistributionRow({
    required this.star,
    required this.count,
    required this.total,
  });

  final int star;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fraction = total == 0 ? 0.0 : count / total;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 12,
            child: Text('$star', style: Theme.of(context).textTheme.labelSmall),
          ),
          const SizedBox(width: 4),
          Icon(Icons.star_rounded, size: 12, color: AppStatusColors.warmAccent),
          const SizedBox(width: 6),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 6,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 20,
            child: Text(
              '$count',
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// One tenant review with stars, comment, and date.
class ReviewTile extends StatelessWidget {
  const ReviewTile({super.key, required this.review});

  final Review review;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              review.tenantName.isEmpty ? 'Tenant review' : review.tenantName,
              softWrap: true,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            StarRating(value: review.stars.toDouble(), size: 15),
            if (review.hasComment) ...[
              const SizedBox(height: 6),
              Text(review.comment, style: textTheme.bodyMedium),
            ],
            const SizedBox(height: 6),
            Text(
              '${review.isHouseReview ? 'Boarding house' : 'Room'} review · '
              '${AppHelpers.formatDate(review.updatedAt)}',
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
