import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/room.dart';
import '../services/data_errors.dart';
import '../services/room_service.dart';

/// Live room directory for the signed-in tenant.
class TenantRoomsProvider extends ChangeNotifier {
  TenantRoomsProvider({RoomService? service})
    : _service = service ?? RoomService();

  final RoomService _service;

  StreamSubscription<List<Room>>? _availableSubscription;
  StreamSubscription<List<Room>>? _mineSubscription;
  StreamSubscription<List<Room>>? _allSubscription;

  final Map<String, List<Room>> _sources = <String, List<Room>>{};
  final Set<String> _loadingSources = <String>{};
  List<Room> _rooms = const <Room>[];
  String? _tenantId;
  String? _errorMessage;
  bool _disposed = false;

  List<Room> get rooms => _rooms;

  bool get isLoading => _loadingSources.isNotEmpty;

  String? get errorMessage => _errorMessage;

  /// Rooms a tenant can still request, newest first.
  List<Room> get availableRooms =>
      _rooms.where((room) => room.isAvailable).toList();

  /// Watches the public available rooms plus the tenant's current rentals.
  ///
  /// The two filtered queries match the room read rule. When [tenantId] is
  /// omitted the legacy unfiltered directory is used, which keeps lightweight
  /// test harnesses and administrator-style callers working.
  void watchAll({String? tenantId, bool force = false}) {
    final cleanTenantId = tenantId?.trim();
    final scoped = cleanTenantId != null && cleanTenantId.isNotEmpty;
    if (!force &&
        (_sources.isNotEmpty || _loadingSources.isNotEmpty) &&
        _tenantId == cleanTenantId) {
      return;
    }

    _cancelSubscriptions();
    _sources.clear();
    _loadingSources.clear();
    _rooms = const <Room>[];
    _errorMessage = null;
    _tenantId = cleanTenantId;

    if (!scoped) {
      _loadingSources.add('all');
      _safeNotify();
      _allSubscription = _listen('all', _service.watchAllRooms());
      return;
    }

    _loadingSources.addAll(<String>['available', 'mine']);
    _safeNotify();
    _availableSubscription = _listen(
      'available',
      _service.watchAvailableRooms(),
    );
    _mineSubscription = _listen(
      'mine',
      _service.watchTenantRooms(cleanTenantId),
    );
  }

  StreamSubscription<List<Room>> _listen(
    String source,
    Stream<List<Room>> stream,
  ) {
    return stream.listen(
      (items) {
        _sources[source] = items;
        _loadingSources.remove(source);
        _merge();
        _safeNotify();
      },
      onError: (Object error) {
        _loadingSources.remove(source);
        _errorMessage = friendlyDataMessage(error);
        _merge();
        _safeNotify();
      },
      onDone: () {
        _loadingSources.remove(source);
        _safeNotify();
      },
    );
  }

  void _merge() {
    final byId = <String, Room>{};
    for (final list in _sources.values) {
      for (final room in list) {
        byId[room.id] = room;
      }
    }
    final merged = byId.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _rooms = merged;
  }

  void retry() => watchAll(tenantId: _tenantId, force: true);

  Room? roomById(String roomId) {
    for (final room in _rooms) {
      if (room.id == roomId) return room;
    }
    return null;
  }

  void stop() {
    _cancelSubscriptions();
    _sources.clear();
    _loadingSources.clear();
    _rooms = const <Room>[];
    _tenantId = null;
    _errorMessage = null;
  }

  void _cancelSubscriptions() {
    _availableSubscription?.cancel();
    _mineSubscription?.cancel();
    _allSubscription?.cancel();
    _availableSubscription = null;
    _mineSubscription = null;
    _allSubscription = null;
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
