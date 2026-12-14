import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/helpers.dart';
import '../../core/review_eligibility.dart';
import '../../core/tenant_rental.dart';
import '../../models/reservation.dart';
import '../../models/review.dart';
import '../../providers/auth_provider.dart';
import '../../providers/reviews_provider.dart';
import '../../providers/tenant_houses_provider.dart';
import '../../providers/tenant_payments_provider.dart';
import '../../providers/tenant_reservations_provider.dart';
import '../../providers/tenant_rooms_provider.dart';
import '../../services/reservation_service.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/rental_summary_card.dart';
import '../../widgets/section_header.dart';
import '../../widgets/tenant_reservation_card.dart';
import 'review_form_screen.dart';
import 'submit_payment_screen.dart';
import 'tenant_room_detail_screen.dart';

/// Tenant rental overview with request history and payment entry points.
class MyRentalScreen extends StatefulWidget {
  const MyRentalScreen({
    super.key,
    required this.onBrowse,
    required this.onOpenPayments,
  });

  final VoidCallback onBrowse;
  final VoidCallback onOpenPayments;

  @override
  State<MyRentalScreen> createState() => _MyRentalScreenState();
}

class _MyRentalScreenState extends State<MyRentalScreen> {
  String? _busyReservationId;

  Future<void> _cancel(Reservation reservation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel request?'),
        content: const Text(
          'The owner will no longer review this reservation request.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep request'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cancel request'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyReservationId = reservation.id);
    try {
      await context.read<TenantReservationsProvider>().cancel(reservation);
      if (!mounted) return;
      AppHelpers.showSnackBar(context, 'Reservation request cancelled.');
    } on ReservationFailure catch (error) {
      if (!mounted) return;
      AppHelpers.showSnackBar(context, error.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      AppHelpers.showSnackBar(
        context,
        'Could not cancel the request. Please try again.',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busyReservationId = null);
    }
  }

  Future<void> _submitPayment(TenantRental rental) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => SubmitPaymentScreen(
          rental: rental,
          house: context.read<TenantHousesProvider>().houseForRoom(rental.room),
          payments: context.read<TenantPaymentsProvider>().payments,
          allowMoveIn: true,
        ),
      ),
    );
  }

  void _openRoom(String roomId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TenantRoomDetailScreen(roomId: roomId),
      ),
    );
  }

  Future<void> _review(
    TenantRental rental, {
    required ReviewTarget target,
    required String reservationId,
    required String houseName,
    Review? existing,
  }) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ReviewFormScreen(
          targetType: target,
          houseId: rental.room.effectiveHouseId,
          roomId: target == ReviewTarget.room ? rental.room.id : null,
          ownerId: rental.room.ownerId,
          reservationId: reservationId,
          title: target == ReviewTarget.room
              ? (rental.room.name.isEmpty ? 'Room' : rental.room.name)
              : houseName,
          subtitle: target == ReviewTarget.room ? houseName : null,
          existing: existing,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final roomsProvider = context.watch<TenantRoomsProvider>();
    final reservationsProvider = context.watch<TenantReservationsProvider>();
    final paymentsProvider = context.watch<TenantPaymentsProvider>();
    final housesProvider = context.watch<TenantHousesProvider>();
    final reviewsProvider = context.watch<ReviewsProvider>();
    final user = context.watch<AuthProvider>().user;
    final rooms = roomsProvider.rooms;
    final reservations = reservationsProvider.reservations;

    final rentals = user == null
        ? const <TenantRental>[]
        : TenantRentalSummary.activeAll(
            tenantId: user.uid,
            reservations: reservations,
            rooms: rooms,
            payments: paymentsProvider.payments,
          );

    final activeReservationIds = rentals
        .map((item) => item.reservation.id)
        .toSet();
    final requests = reservationsProvider.activeRequests
        .where((item) => !activeReservationIds.contains(item.id))
        .toList();
    final history = reservations
        .where(
          (item) =>
              item.status == ReservationStatus.declined ||
              item.status == ReservationStatus.cancelled,
        )
        .take(5)
        .toList();

    final error =
        reservationsProvider.errorMessage ??
        roomsProvider.errorMessage ??
        paymentsProvider.errorMessage;
    final loading =
        reservationsProvider.isLoading &&
        roomsProvider.isLoading &&
        reservations.isEmpty;

    if (loading) {
      return const LoadingView(message: 'Loading your rental...');
    }

    Widget rentalCard(TenantRental item) {
      final houseName =
          housesProvider.houseForRoom(item.room)?.name ?? 'Boarding house';
      final roomReview = user == null
          ? null
          : reviewsProvider.reviewByTenant(
              tenantId: user.uid,
              targetType: ReviewTarget.room,
              houseId: item.room.effectiveHouseId,
              roomId: item.room.id,
            );
      final houseReview = user == null
          ? null
          : reviewsProvider.reviewByTenant(
              tenantId: user.uid,
              targetType: ReviewTarget.house,
              houseId: item.room.effectiveHouseId,
            );
      final roomReservation = user == null
          ? null
          : ReviewEligibility.approvedReservationForRoom(
              tenantId: user.uid,
              roomId: item.room.id,
              reservations: reservations,
            );
      final houseReservation = user == null
          ? null
          : ReviewEligibility.approvedReservationForHouse(
              tenantId: user.uid,
              houseId: item.room.effectiveHouseId,
              reservations: reservations,
            );
      return RentalSummaryCard(
        rental: item,
        houseName: houseName,
        onSubmitPayment: () => _submitPayment(item),
        onViewRoom: () => _openRoom(item.room.id),
        onReviewRoom: roomReservation == null
            ? null
            : () => _review(
                item,
                target: ReviewTarget.room,
                reservationId: roomReservation.id,
                houseName: houseName,
                existing: roomReview,
              ),
        onReviewHouse: houseReservation == null
            ? null
            : () => _review(
                item,
                target: ReviewTarget.house,
                reservationId: houseReservation.id,
                houseName: houseName,
                existing: houseReview,
              ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        roomsProvider.retry();
        reservationsProvider.retry();
        paymentsProvider.retry();
        await Future<void>.delayed(const Duration(milliseconds: 600));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: <Widget>[
          if (error != null)
            ErrorView(
              message: error,
              onRetry: () {
                roomsProvider.retry();
                reservationsProvider.retry();
                paymentsProvider.retry();
              },
            ),
          if (rentals.isNotEmpty) ...[
            for (final item in rentals) ...<Widget>[
              rentalCard(item),
              const SizedBox(height: 12),
            ],
            OutlinedButton.icon(
              onPressed: widget.onOpenPayments,
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('View payment history'),
            ),
          ] else
            EmptyState(
              icon: Icons.home_work_outlined,
              title: 'No active rental yet',
              message:
                  'Reserve a room to see your rent, due dates, and payment '
                  'history here.',
              action: FilledButton.icon(
                onPressed: widget.onBrowse,
                icon: const Icon(Icons.search_rounded),
                label: const Text('Browse houses'),
              ),
            ),
          if (requests.isNotEmpty) ...[
            const SizedBox(height: 22),
            const SectionHeader(title: 'Your requests'),
            const SizedBox(height: 8),
            for (final reservation in requests) ...<Widget>[
              TenantReservationCard(
                reservation: reservation,
                room: roomsProvider.roomById(reservation.roomId),
                busy: _busyReservationId == reservation.id,
                onCancel: () => _cancel(reservation),
              ),
              const SizedBox(height: 10),
            ],
          ],
          if (history.isNotEmpty) ...[
            const SizedBox(height: 22),
            const SectionHeader(
              title: 'Recent history',
              subtitle: 'Declined and cancelled requests',
            ),
            const SizedBox(height: 8),
            for (final reservation in history) ...<Widget>[
              TenantReservationCard(
                reservation: reservation,
                room: roomsProvider.roomById(reservation.roomId),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ],
      ),
    );
  }
}
