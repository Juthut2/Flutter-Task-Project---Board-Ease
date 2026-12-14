import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/boarding_house.dart';
import '../../models/review.dart';
import '../../providers/auth_provider.dart';
import '../../providers/boarding_house_provider.dart';
import '../../providers/reviews_provider.dart';
import '../../providers/rooms_provider.dart';
import '../../services/review_service.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/review_section.dart';
import '../../widgets/section_header.dart';

/// Read-only review list for the signed-in owner's houses and rooms.
///
/// Owners never create or edit tenant reviews; this screen only reflects what
/// tenants submitted.
class OwnerReviewsScreen extends StatelessWidget {
  const OwnerReviewsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final houses = context.watch<BoardingHouseProvider>();
    final rooms = context.watch<RoomsProvider>();
    final reviewsProvider = context.watch<ReviewsProvider>();
    if (user == null) return const SizedBox.shrink();

    final ownHouses = <String, BoardingHouse>{
      for (final house in houses.houses)
        if (house.ownerId == user.uid) house.id: house,
    };
    final ownReviews = reviewsProvider
        .forOwner(user.uid)
        .where((review) => ownHouses.containsKey(review.houseId))
        .toList();
    final selected = houses.selectedHouseId;
    final visible = selected == null
        ? ownReviews
        : ownReviews.where((review) => review.houseId == selected).toList();
    final summary = selected == null
        ? reviewsProvider.ownerSummary(user.uid)
        : reviewsProvider.houseSummary(selected);

    String houseName(String id) => ownHouses[id]?.name ?? 'Boarding house';
    String roomName(Review review) {
      if (review.isHouseReview) return 'Boarding house review';
      final room = rooms.roomById(review.roomId);
      return room == null ? 'Room review' : room.name;
    }

    return RefreshIndicator(
      onRefresh: () async {
        reviewsProvider.retry();
        await Future<void>.delayed(const Duration(milliseconds: 600));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: <Widget>[
          SectionHeader(
            title: selected == null ? 'All house reviews' : 'Reviews',
            subtitle: selected == null
                ? 'Ratings left by tenants across your boarding houses'
                : 'Ratings for ${houseName(selected)}',
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: RatingSummaryView(summary: summary),
            ),
          ),
          const SizedBox(height: 18),
          if (visible.isEmpty)
            const EmptyState(
              icon: Icons.star_outline_rounded,
              title: 'No reviews yet',
              message:
                  'Reviews appear after tenants rate a boarding house or room '
                  'from their rental.',
            )
          else
            for (final review in visible) ...<Widget>[
              ReviewTile(review: review),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                child: Text(
                  '${houseName(review.houseId)} · ${roomName(review)} · '
                  '${ReviewService.updatedLabel(review)}',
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
}
