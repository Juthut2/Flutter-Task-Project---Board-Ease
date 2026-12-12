import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/tenant_rental.dart';
import '../models/app_user.dart';
import '../models/reservation.dart';
import '../models/room.dart';
import '../models/tenant_snapshot.dart';
import '../services/data_errors.dart';
import '../services/reservation_service.dart';

/// Live reservation requests for the signed-in tenant.
class TenantReservationsProvider extends ChangeNotifier {
  TenantReservationsProvider({ReservationService? service})
    // ignore: prefer_initializing_formals
    : _service = service;

  ReservationService? _service;

  /// Created on first use so the provider is safe to construct before
  /// Firebase is initialised (for example in widget tests).
  ReservationService get _client => _service ??= ReservationService();

  StreamSubscription<List<Reservation>>? _subscription;
  List<Reservation> _reservations = const <Reservation>[];
  bool _isLoading = true;
  String? _errorMessage;
  String? _tenantId;
  AppUser? _user;
  bool _disposed = false;

  List<Reservation> get reservations => _reservations;

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  /// Re-subscribes whenever the signed-in tenant changes and clears requests
  /// on sign-out or when an owner is signed in.
  void syncWithUser(AppUser? user) {
    if (user == null || !user.isTenant || user.uid.isEmpty) {
      _user = null;
      _tenantId = null;
      _subscription?.cancel();
      _subscription = null;
      _reservations = const <Reservation>[];
      _isLoading = true;
      _errorMessage = null;
      _safeNotify();
      return;
    }
    _user = user;
    if (_tenantId != user.uid || _subscription == null) {
      watchMine(user.uid, force: true);
    }
  }

  void watchMine(String tenantId, {bool force = false}) {
    if (!force && _tenantId == tenantId && _subscription != null) return;
    _tenantId = tenantId;
    _subscription?.cancel();
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    _subscription = _client
        .watchTenantReservations(tenantId)
        .listen(
          (items) {
            _reservations = items;
            _isLoading = false;
            _errorMessage = null;
            _safeNotify();
          },
          onError: (Object error) {
            _errorMessage = friendlyDataMessage(error);
            _isLoading = false;
            _safeNotify();
          },
          onDone: () {
            _isLoading = false;
            _safeNotify();
          },
        );
  }

  void retry() {
    final tenantId = _tenantId;
    if (tenantId == null) return;
    watchMine(tenantId, force: true);
  }

  Future<void> create({required Room room, required DateTime moveInDate}) {
    final tenantId = _tenantId;
    final user = _user;
    if (tenantId == null || user == null) {
      throw const ReservationFailure('Sign in again to reserve a room.');
    }
    return _client.createReservation(
      roomId: room.id,
      houseId: room.effectiveHouseId,
      ownerId: room.ownerId,
      tenantId: tenantId,
      tenantSnapshot: TenantSnapshot.fromUser(user),
      moveInDate: moveInDate,
    );
  }

  Future<void> cancel(Reservation reservation) {
    return _client.cancelReservation(reservation.id);
  }

  Reservation? blockingForRoom(String roomId) {
    return TenantRentalSummary.blockingReservation(_reservations, roomId);
  }

  List<Reservation> get activeRequests => _reservations
      .where(
        (item) =>
            item.status == ReservationStatus.pending ||
            item.status == ReservationStatus.approved,
      )
      .toList();

  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _tenantId = null;
    _user = null;
    _reservations = const <Reservation>[];
    _isLoading = true;
    _errorMessage = null;
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }
}
