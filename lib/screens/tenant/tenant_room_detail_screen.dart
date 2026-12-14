import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/review_eligibility.dart';
import '../../models/boarding_house.dart';
import '../../models/review.dart';
import '../../models/room.dart';
import '../../providers/auth_provider.dart';
import '../../providers/reviews_provider.dart';
import '../../providers/tenant_houses_provider.dart';
import '../../providers/tenant_reservations_provider.dart';
import '../../providers/tenant_rooms_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/review_section.dart';
import '../../widgets/section_header.dart';
import '../../widgets/tenant_room_detail_body.dart';
import 'reserve_room_screen.dart';
import 'review_form_screen.dart';

/// Full room details for tenants with a reservation entry point.
class TenantRoomDetailScreen extends StatelessWidget {
  const TenantRoomDetailScreen({super.key, required this.roomId});

  final String roomId;

  Future<void> _reserve(
    BuildContext context,
    Room room,
    BoardingHouse? house,
  ) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ReserveRoomScreen(room: room, house: house),
      ),
    );
  }

  Future<void> _review(
    BuildContext context, {
    required Room room,
    required BoardingHouse? house,
    required String reservationId,
    Review? existing,
  }) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ReviewFormScreen(
          targetType: ReviewTarget.room,
          houseId: room.effectiveHouseId,
          roomId: room.id,
          ownerId: room.ownerId,
          reservationId: reservationId,
          title: room.name.isEmpty ? 'Room' : room.name,
          subtitle: house?.name,
          existing: existing,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final roomsProvider = context.watch<TenantRoomsProvider>();
    final housesProvider = context.watch<TenantHousesProvider>();
    final reservations = context.watch<TenantReservationsProvider>();
    final reviewsProvider = context.watch<ReviewsProvider>();
    final room = roomsProvider.roomById(roomId);
    if (room == null) {
      final error = roomsProvider.errorMessage;
      return Scaffold(
        appBar: AppBar(title: const Text('Room details')),
        body: roomsProvider.isLoading
            ? const LoadingView(message: 'Loading room...')
            : error != null
            ? ErrorView(message: error, onRetry: roomsProvider.retry)
            : const EmptyState(
                icon: Icons.home_work_outlined,
                title: 'Room not found',
                message: 'This room may no longer be listed.',
              ),
      );
    }

    final user = context.watch<AuthProvider>().user;
    final blocking = reservations.blockingForRoom(room.id);
    final canReserve = room.isAvailable && blocking == null;
    final house = housesProvider.houseForRoom(room);

    final roomReviews = reviewsProvider.forRoom(room.id);
    final roomSummary = reviewsProvider.roomSummary(room.id);
    final houseSummary = reviewsProvider.houseSummary(room.effectiveHouseId);
    final existingReview = user == null
        ? null
        : reviewsProvider.reviewByTenant(
            tenantId: user.uid,
            targetType: ReviewTarget.room,
            houseId: room.effectiveHouseId,
            roomId: room.id,
          );
    final approvedReservation = user == null
        ? null
        : ReviewEligibility.approvedReservationForRoom(
            tenantId: user.uid,
            roomId: room.id,
            reservations: reservations.reservations,
          );

    return Scaffold(
      appBar: AppBar(title: const Text('Room details')),
      body: TenantRoomDetailBody(
        room: room,
        house: house,
        blocking: blocking,
        canReserve: canReserve,
        onReserve: () => _reserve(context, room, house),
        reviewSection: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SectionHeader(
              title: 'Room reviews',
              subtitle: roomSummary.hasReviews
                  ? '${roomSummary.count} '
                        '${roomSummary.count == 1 ? 'tenant review' : 'tenant reviews'}'
                  : 'Only tenants who rented this room can review it',
            ),
            const SizedBox(height: 10),
            RatingSummaryView(summary: roomSummary),
            if (houseSummary.hasReviews) ...[
              const SizedBox(height: 6),
              Text(
                'Boarding house rating: '
                '${houseSummary.average.toStringAsFixed(1)} / 5',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (approvedReservation != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _review(
                  context,
                  room: room,
                  house: house,
                  reservationId: approvedReservation.id,
                  existing: existingReview,
                ),
                icon: const Icon(Icons.rate_review_outlined),
                label: Text(
                  existingReview == null
                      ? 'Rate this room'
                      : 'Update your review',
                ),
              ),
            ],
            if (roomReviews.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final review in roomReviews) ...<Widget>[
                ReviewTile(review: review),
                const SizedBox(height: 8),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
