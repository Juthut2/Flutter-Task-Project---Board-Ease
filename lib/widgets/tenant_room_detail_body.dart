import 'package:material_ui/material_ui.dart';

import '../core/helpers.dart';
import '../models/boarding_house.dart';
import '../models/reservation.dart';
import '../models/room.dart';
import 'house_policy_card.dart';
import 'room_info_card.dart';
import 'room_photo_gallery.dart';
import 'section_header.dart';
import 'status_chip.dart';

/// Tenant-facing room details body with the reservation call to action.
class TenantRoomDetailBody extends StatelessWidget {
  const TenantRoomDetailBody({
    super.key,
    required this.room,
    this.house,
    required this.blocking,
    required this.canReserve,
    required this.onReserve,
    this.reviewSection,
  });

  final Room room;
  final BoardingHouse? house;
  final Reservation? blocking;
  final bool canReserve;
  final VoidCallback onReserve;

  /// Optional rating/review block supplied by the tenant room screen.
  final Widget? reviewSection;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: <Widget>[
        RoomPhotoGallery(photos: room.photos),
        const SizedBox(height: 16),
        if (house != null && house!.name.trim().isNotEmpty) ...[
          _HouseCard(house: house!),
          const SizedBox(height: 14),
        ],
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            StatusChip.room(room.status),
            Text(
              'Listed ${AppHelpers.formatDate(room.createdAt)}',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          room.name.isEmpty ? 'Untitled room' : room.name,
          style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              Icons.location_on_outlined,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                room.fullAddress.isEmpty ? 'Address not set' : room.fullAddress,
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            Expanded(
              child: RoomInfoCard(
                label: 'Monthly rent',
                value: AppHelpers.formatCurrency(room.monthlyRate),
                icon: Icons.payments_outlined,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: RoomInfoCard(
                label: 'Deposit',
                value: AppHelpers.formatCurrency(room.deposit),
                icon: Icons.savings_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        RoomInfoCard(
          label: 'Capacity',
          value: '${room.capacity} ${room.capacity == 1 ? 'person' : 'people'}',
          icon: Icons.people_outline_rounded,
          horizontal: true,
        ),
        if (house != null) ...[
          const SizedBox(height: 10),
          RoomInfoCard(
            label: 'Move-in cost',
            value: AppHelpers.formatCurrency(
              house!.moveInCost(room.monthlyRate),
            ),
            icon: Icons.savings_outlined,
            horizontal: true,
          ),
        ],
        if (blocking != null) ...[
          const SizedBox(height: 18),
          _ReservationNotice(reservation: blocking!),
        ],
        const SizedBox(height: 22),
        const SectionHeader(title: 'Description'),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              room.description.isEmpty
                  ? 'No description provided.'
                  : room.description,
              style: textTheme.bodyMedium,
            ),
          ),
        ),
        if (room.amenities.isNotEmpty) ...[
          const SizedBox(height: 22),
          const SectionHeader(title: 'Amenities'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: room.amenities
                .map((amenity) => Chip(label: Text(amenity)))
                .toList(),
          ),
        ],
        if (house != null) ...[
          const SizedBox(height: 22),
          const SectionHeader(title: 'House policies'),
          const SizedBox(height: 8),
          HousePolicyCard(rules: house!.rules),
        ],
        if (room.rules.isNotEmpty) ...[
          const SizedBox(height: 22),
          const SectionHeader(title: 'Room rules'),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(room.rules, style: textTheme.bodyMedium),
            ),
          ),
        ],
        if (canReserve) ...[
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: onReserve,
            icon: const Icon(Icons.event_available_rounded),
            label: Text(_buttonLabel()),
          ),
          const SizedBox(height: 8),
          Text(
            'The owner reviews every request before it is confirmed.',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ] else ...[
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: null,
            icon: const Icon(Icons.event_available_rounded),
            label: Text(_buttonLabel()),
          ),
          const SizedBox(height: 8),
          Text(
            'Reservation is unavailable for this room right now.',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        if (reviewSection != null) ...[
          const SizedBox(height: 24),
          reviewSection!,
        ],
      ],
    );
  }

  String _buttonLabel() {
    if (!room.isAvailable) return 'Not available';
    if (blocking != null) {
      return blocking!.status == ReservationStatus.pending
          ? 'Request pending'
          : 'You rent this room';
    }
    return 'Reserve this room';
  }
}

class _HouseCard extends StatelessWidget {
  const _HouseCard({required this.house});

  final BoardingHouse house;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.apartment_rounded, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    house.name,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (house.description.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(house.description, style: textTheme.bodySmall),
            ],
            if (house.fullAddress.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                house.fullAddress,
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (house.contactPhone.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Contact ${house.contactPhone}',
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReservationNotice extends StatelessWidget {
  const _ReservationNotice({required this.reservation});

  final Reservation reservation;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final pending = reservation.status == ReservationStatus.pending;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: <Widget>[
            StatusChip.reservation(reservation.status),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                pending
                    ? 'Your request is waiting for owner approval.'
                    : 'This is your current rental.',
                style: textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
