import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/boarding_house.dart';
import '../models/maintenance_request.dart';
import '../models/payment.dart';
import '../models/reservation.dart';
import '../models/review.dart';
import '../models/room.dart';
import '../services/admin_service.dart';
import '../services/data_errors.dart';

/// Live platform-wide monitoring data for the administrator shell.
class AdminProvider extends ChangeNotifier {
  // ignore: prefer_initializing_formals
  AdminProvider({AdminService? service}) : _service = service;

  AdminService? _service;

  AdminService get _client => _service ??= AdminService();

  static const int _streamCount = 7;

  final List<StreamSubscription<Object?>> _subscriptions =
      <StreamSubscription<Object?>>[];
  List<AppUser> _users = const <AppUser>[];
  List<BoardingHouse> _houses = const <BoardingHouse>[];
  List<Room> _rooms = const <Room>[];
  List<Reservation> _reservations = const <Reservation>[];
  List<Payment> _payments = const <Payment>[];
  List<MaintenanceRequest> _maintenance = const <MaintenanceRequest>[];
  List<Review> _reviews = const <Review>[];
  int _remaining = 0;
  bool _started = false;
  String? _errorMessage;
  bool _disposed = false;

  List<AppUser> get users => _users;
  List<BoardingHouse> get houses => _houses;
  List<Room> get rooms => _rooms;
  List<Reservation> get reservations => _reservations;
  List<Payment> get payments => _payments;
  List<MaintenanceRequest> get maintenance => _maintenance;
  List<Review> get reviews => _reviews;

  bool get isLoading => _started && _remaining > 0 && _errorMessage == null;

  bool get hasLoadedOnce => _started && _remaining == 0;

  String? get errorMessage => _errorMessage;

  List<AppUser> get owners =>
      _users.where((user) => user.isOwner).toList(growable: false);

  List<AppUser> get tenants =>
      _users.where((user) => user.isTenant).toList(growable: false);

  List<AppUser> get admins =>
      _users.where((user) => user.isAdmin).toList(growable: false);

  List<BoardingHouse> get activeHouses =>
      _houses.where((house) => !house.archived).toList(growable: false);

  int get occupiedRooms =>
      _rooms.where((room) => room.status == RoomStatus.occupied).length;

  int get availableRooms =>
      _rooms.where((room) => room.status == RoomStatus.available).length;

  int get pendingReservations => _reservations
      .where((item) => item.status == ReservationStatus.pending)
      .length;

  int get pendingPayments =>
      _payments.where((item) => item.status == PaymentStatus.pending).length;

  int get pendingMaintenance => _maintenance
      .where((item) => item.status == MaintenanceStatus.pending)
      .length;

  double get reviewAverage {
    if (_reviews.isEmpty) return 0;
    final total = _reviews.fold<int>(0, (sum, item) => sum + item.stars);
    return total / _reviews.length;
  }

  BoardingHouse? houseById(String houseId) {
    for (final house in _houses) {
      if (house.id == houseId) return house;
    }
    return null;
  }

  Room? roomById(String roomId) {
    for (final room in _rooms) {
      if (room.id == roomId) return room;
    }
    return null;
  }

  AppUser? userById(String uid) {
    for (final user in _users) {
      if (user.uid == uid) return user;
    }
    return null;
  }

  void start({bool force = false}) {
    if (_started && !force) return;
    stop();
    _started = true;
    _remaining = _streamCount;
    _errorMessage = null;
    _safeNotify();

    _listen(_client.watchUsers(), (items) => _users = items);
    _listen(_client.watchHouses(), (items) => _houses = items);
    _listen(_client.watchRooms(), (items) => _rooms = items);
    _listen(_client.watchReservations(), (items) => _reservations = items);
    _listen(_client.watchPayments(), (items) => _payments = items);
    _listen(_client.watchMaintenance(), (items) => _maintenance = items);
    _listen(_client.watchReviews(), (items) => _reviews = items);
  }

  void retry() => start(force: true);

  void _listen<T>(Stream<List<T>> stream, void Function(List<T>) assign) {
    late final StreamSubscription<List<T>> subscription;
    subscription = stream.listen(
      (items) {
        assign(items);
        _remaining = (_remaining - 1).clamp(0, _streamCount);
        _safeNotify();
      },
      onError: (Object error) {
        _remaining = (_remaining - 1).clamp(0, _streamCount);
        _errorMessage = friendlyDataMessage(error);
        _safeNotify();
      },
      onDone: () {
        _safeNotify();
      },
    );
    _subscriptions.add(subscription);
  }

  void stop() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _subscriptions.clear();
    _remaining = 0;
    _started = false;
    _errorMessage = null;
    _users = const <AppUser>[];
    _houses = const <BoardingHouse>[];
    _rooms = const <Room>[];
    _reservations = const <Reservation>[];
    _payments = const <Payment>[];
    _maintenance = const <MaintenanceRequest>[];
    _reviews = const <Review>[];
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
