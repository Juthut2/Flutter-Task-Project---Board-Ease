import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/helpers.dart';
import '../../core/tenant_rental.dart';
import '../../models/review.dart';
import '../../providers/admin_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/review_section.dart';
import '../../widgets/section_header.dart';

/// House and room reviews submitted by tenants.
class AdminReviewsScreen extends StatefulWidget {
  const AdminReviewsScreen({super.key});

  @override
  State<AdminReviewsScreen> createState() => _AdminReviewsScreenState();
}

class _AdminReviewsScreenState extends State<AdminReviewsScreen> {
  ReviewTarget? _filter;

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    if (admin.isLoading && !admin.hasLoadedOnce) {
      return const Center(child: LoadingView(message: 'Loading reviews...'));
    }

    final all = [...admin.reviews]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final visible = _filter == null
        ? all
        : all.where((review) => review.targetType == _filter).toList();
    final summary = RatingSummary.fromStars(
      visible.map((review) => review.stars),
    );

    return RefreshIndicator(
      onRefresh: () async {
        admin.retry();
        await Future<void>.delayed(const Duration(milliseconds: 600));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: <Widget>[
          SectionHeader(
            title: 'Reviews',
            subtitle:
                '${all.length} ${all.length == 1 ? 'review' : 'reviews'} · '
                '${all.where((review) => review.isHouseReview).length} house · '
                '${all.where((review) => review.isRoomReview).length} room',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              ChoiceChip(
                label: Text('All (${all.length})'),
                selected: _filter == null,
                onSelected: (_) => setState(() => _filter = null),
              ),
              ChoiceChip(
                label: Text(
                  'Boarding houses '
                  '(${all.where((review) => review.isHouseReview).length})',
                ),
                selected: _filter == ReviewTarget.house,
                onSelected: (_) => setState(() => _filter = ReviewTarget.house),
              ),
              ChoiceChip(
                label: Text(
                  'Rooms '
                  '(${all.where((review) => review.isRoomReview).length})',
                ),
                selected: _filter == ReviewTarget.room,
                onSelected: (_) => setState(() => _filter = ReviewTarget.room),
              ),
            ],
          ),
          if (admin.errorMessage != null) ...<Widget>[
            const SizedBox(height: 12),
            ErrorView(message: admin.errorMessage!, onRetry: admin.retry),
          ],
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: RatingSummaryView(summary: summary),
            ),
          ),
          const SizedBox(height: 16),
          if (visible.isEmpty)
            const EmptyState(
              icon: Icons.star_outline_rounded,
              title: 'No reviews',
              message: 'Tenant reviews appear here after they rate a stay.',
            )
          else
            for (final review in visible) ...<Widget>[
              ReviewTile(review: review),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                child: Text(
                  _targetLabel(review, admin),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }

  String _targetLabel(Review review, AdminProvider admin) {
    final house = admin.houseById(review.houseId)?.name ?? 'Boarding house';
    final room = review.isHouseReview
        ? ''
        : admin.roomById(review.roomId)?.name ?? 'Room';
    final target = room.isEmpty ? house : '$house · $room';
    return '$target · ${AppHelpers.formatDate(review.updatedAt)}';
  }
}
