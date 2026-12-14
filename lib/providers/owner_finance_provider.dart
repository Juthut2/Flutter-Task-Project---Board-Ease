import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/payment.dart';
import '../models/room.dart';
import '../services/data_errors.dart';
import '../services/payment_service.dart';
import '../services/room_service.dart';

/// Live rooms and payments for every boarding house owned by one owner.
///
/// The finance screen starts this only when the owner chooses the "All houses"
/// scope, so the normal per-house streams are not duplicated. Both queries use
/// a single `ownerId` equality filter, which the existing rules permit and
/// which needs no composite index.
class OwnerFinanceProvider extends ChangeNotifier {
  OwnerFinanceProvider({
    RoomService? roomService,
    PaymentService? paymentService,
  }) {
    _roomService = roomService;
    _paymentService = paymentService;
  }

  RoomService? _roomService;
  PaymentService? _paymentService;

  RoomService get _roomApi => _roomService ??= RoomService();

  PaymentService get _paymentApi => _paymentService ??= PaymentService();

  StreamSubscription<List<Room>>? _roomSubscription;
  StreamSubscription<List<Payment>>? _paymentSubscription;
  List<Room> _rooms = const <Room>[];
  List<Payment> _payments = const <Payment>[];
  bool _roomsLoading = true;
  bool _paymentsLoading = true;
  String? _roomsError;
  String? _paymentsError;
  String? _ownerId;
  int _generation = 0;
  bool _disposed = false;

  List<Room> get rooms => _rooms;

  List<Payment> get payments => _payments;

  bool get isLoading => _roomsLoading || _paymentsLoading;

  /// The first failure from either stream, or null when both are healthy.
  String? get errorMessage => _roomsError ?? _paymentsError;

  bool get isWatching => _ownerId != null;

  /// Starts (or refreshes) the owner-wide portfolio streams.
  void watchOwner(String ownerId, {bool force = false}) {
    if (ownerId.trim().isEmpty) return;
    if (!force && _ownerId == ownerId && _roomSubscription != null) return;
    _ownerId = ownerId;
    _roomSubscription?.cancel();
    _paymentSubscription?.cancel();
    final generation = ++_generation;
    _roomsLoading = true;
    _paymentsLoading = true;
    _roomsError = null;
    _paymentsError = null;
    _safeNotify();

    _roomSubscription = _roomApi
        .watchOwnerRooms(ownerId)
        .listen(
          (rooms) {
            if (generation != _generation) return;
            _rooms = rooms;
            _roomsLoading = false;
            _roomsError = null;
            _safeNotify();
          },
          onError: (Object error) {
            if (generation != _generation) return;
            logDataError(error);
            _roomsLoading = false;
            _roomsError = friendlyDataMessage(error);
            _safeNotify();
          },
          onDone: () {
            if (generation != _generation) return;
            _roomsLoading = false;
            _safeNotify();
          },
        );

    _paymentSubscription = _paymentApi
        .watchOwnerPayments(ownerId)
        .listen(
          (payments) {
            if (generation != _generation) return;
            _payments = payments;
            _paymentsLoading = false;
            _paymentsError = null;
            _safeNotify();
          },
          onError: (Object error) {
            if (generation != _generation) return;
            logDataError(error);
            _paymentsLoading = false;
            _paymentsError = friendlyDataMessage(error);
            _safeNotify();
          },
          onDone: () {
            if (generation != _generation) return;
            _paymentsLoading = false;
            _safeNotify();
          },
        );
  }

  void retry() {
    final ownerId = _ownerId;
    if (ownerId == null) return;
    watchOwner(ownerId, force: true);
  }

  /// Stops the portfolio listeners, e.g. when the owner returns to one house.
  void stop() {
    _generation++;
    _ownerId = null;
    _roomSubscription?.cancel();
    _roomSubscription = null;
    _paymentSubscription?.cancel();
    _paymentSubscription = null;
    _rooms = const <Room>[];
    _payments = const <Payment>[];
    _roomsLoading = true;
    _paymentsLoading = true;
    _roomsError = null;
    _paymentsError = null;
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _roomSubscription?.cancel();
    _paymentSubscription?.cancel();
    super.dispose();
  }
}
