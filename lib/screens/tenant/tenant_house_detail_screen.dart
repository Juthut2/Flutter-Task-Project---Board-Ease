import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/review_eligibility.dart';
import '../../core/helpers.dart';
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
import '../../widgets/house_policy_card.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/review_section.dart';
import '../../widgets/room_card.dart';
import '../../widgets/section_header.dart';
import 'review_form_screen.dart';
import 'tenant_room_detail_screen.dart';

/// Public boarding house details and the available rooms inside that house.
class TenantHouseDetailScreen extends StatelessWidget {
  const TenantHouseDetailScreen({super.key, required this.houseId});

  final String houseId;

  Future<void> _openReview(
    BuildContext context, {
    required BoardingHouse house,
    required String reservationId,
    Review? existing,
  }) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ReviewFormScreen(
          targetType: ReviewTarget.house,
          houseId: house.id,
          ownerId: house.ownerId,
          reservationId: reservationId,
          title: house.name.isEmpty ? 'Boarding house' : house.name,
          subtitle: house.fullAddress,
          existing: existing,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final housesProvider = context.watch<TenantHousesProvider>();
    final roomsProvider = context.watch<TenantRoomsProvider>();
    final reservationsProvider = context.watch<TenantReservationsProvider>();
    final reviewsProvider = context.watch<ReviewsProvider>();
    final user = context.watch<AuthProvider>().user;
    final house = housesProvider.houseById(houseId);
    if (house == null) {
      final error = housesProvider.errorMessage ?? roomsProvider.errorMessage;
      return Scaffold(
        appBar: AppBar(title: const Text('Boarding house')),
        body: housesProvider.isLoading || roomsProvider.isLoading
            ? const LoadingView(message: 'Loading boarding house...')
            : error != null
            ? ErrorView(
                message: error,
                onRetry: () {
                  housesProvider.retry();
                  roomsProvider.retry();
                },
              )
            : const EmptyState(
                icon: Icons.apartment_outlined,
                title: 'Boarding house not found',
                message: 'This house may no longer be listed.',
              ),
      );
    }

    final rooms = roomsProvider.availableRooms
        .where((room) => room.effectiveHouseId == house.id)
        .toList();
    final houseReviews = reviewsProvider.forHouse(house.id);
    final houseSummary = reviewsProvider.houseSummary(house.id);
    final existingReview = user == null
        ? null
        : reviewsProvider.reviewByTenant(
            tenantId: user.uid,
            targetType: ReviewTarget.house,
            houseId: house.id,
          );
    final approvedReservation = user == null
        ? null
        : ReviewEligibility.approvedReservationForHouse(
            tenantId: user.uid,
            houseId: house.id,
            reservations: reservationsProvider.reservations,
          );

    return Scaffold(
      appBar: AppBar(title: const Text('Boarding house')),
      body: RefreshIndicator(
        onRefresh: () async {
          housesProvider.retry();
          roomsProvider.retry();
          await Future<void>.delayed(const Duration(milliseconds: 600));
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: <Widget>[
            if (house.photoUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 16 / 8,
                  child: CachedNetworkImage(
                    imageUrl: house.photoUrl!,
                    fit: BoxFit.cover,
                    placeholder: (_, _) => const _HousePhotoPlaceholder(),
                    errorWidget: (_, _, _) => const _HousePhotoPlaceholder(),
                  ),
                ),
              )
            else
              const _HousePhotoPlaceholder(),
            const SizedBox(height: 16),
            Text(
              house.name.isEmpty ? 'Boarding house' : house.name,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            _IconLine(
              icon: Icons.location_on_outlined,
              text: house.fullAddress.isEmpty
                  ? 'Address not set'
                  : house.fullAddress,
            ),
            if (house.contactPhone.trim().isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              _IconLine(icon: Icons.phone_outlined, text: house.contactPhone),
            ],
            if (house.description.trim().isNotEmpty) ...<Widget>[
              const SizedBox(height: 16),
              Text(
                house.description,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: 20),
            const SectionHeader(
              title: 'House policies',
              subtitle: 'Advance, deposit, and monthly rent schedule',
            ),
            const SizedBox(height: 8),
            HousePolicyCard(rules: house.rules),
            const SizedBox(height: 10),
            _MoveInNote(house: house, rooms: rooms),
            const SizedBox(height: 22),
            SectionHeader(
              title: 'Tenant reviews',
              subtitle: houseSummary.hasReviews
                  ? '${houseSummary.count} '
                        '${houseSummary.count == 1 ? 'tenant review' : 'tenant reviews'}'
                  : 'Only tenants who rented here can leave a review',
            ),
            const SizedBox(height: 10),
            RatingSummaryView(summary: houseSummary),
            if (approvedReservation != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _openReview(
                  context,
                  house: house,
                  reservationId: approvedReservation.id,
                  existing: existingReview,
                ),
                icon: const Icon(Icons.rate_review_outlined),
                label: Text(
                  existingReview == null
                      ? 'Rate this boarding house'
                      : 'Update your review',
                ),
              ),
            ],
            if (houseReviews.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final review in houseReviews) ...<Widget>[
                ReviewTile(review: review),
                const SizedBox(height: 8),
              ],
            ],
            const SizedBox(height: 22),
            SectionHeader(
              title: 'Available rooms',
              subtitle: rooms.isEmpty
                  ? 'No rooms are available in this house right now'
                  : '${rooms.length} '
                        '${rooms.length == 1 ? 'room' : 'rooms'} available',
            ),
            const SizedBox(height: 10),
            if (rooms.isEmpty)
              const EmptyState(
                icon: Icons.meeting_room_outlined,
                title: 'No available rooms',
                message:
                    'All rooms in this house are occupied or reserved. Check '
                    'another boarding house.',
              )
            else
              for (final room in rooms) ...<Widget>[
                RoomCard(
                  room: room,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => TenantRoomDetailScreen(roomId: room.id),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }
}

class _MoveInNote extends StatelessWidget {
  const _MoveInNote({required this.house, required this.rooms});

  final BoardingHouse house;
  final List<Room> rooms;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final sampleRate = rooms.isEmpty ? 0.0 : rooms.first.monthlyRate;
    return Card(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              Icons.info_outline_rounded,
              size: 20,
              color: scheme.onSecondaryContainer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Move-in cost is '
                '${house.rules.advanceMonths} advance month(s) plus '
                '${house.rules.depositMonths} deposit month(s) of rent.'
                '${sampleRate > 0 ? ' For a ${AppHelpers.formatCurrency(sampleRate)} room that is ${AppHelpers.formatCurrency(house.moveInCost(sampleRate))}.' : ''}',
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSecondaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IconLine extends StatelessWidget {
  const _IconLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, size: 18, color: scheme.onSurfaceVariant),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _HousePhotoPlaceholder extends StatelessWidget {
  const _HousePhotoPlaceholder();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 150,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(
        Icons.apartment_rounded,
        size: 44,
        color: scheme.onSurfaceVariant,
      ),
    );
  }
}
