import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/boarding_house.dart';
import '../models/room.dart';
import '../services/boarding_house_service.dart';
import '../services/data_errors.dart';

/// Live boarding-house directory used by tenant browsing and room details.
///
/// Tenants may read the public house documents; they cannot edit them.
class TenantHousesProvider extends ChangeNotifier {
  // ignore: prefer_initializing_formals
  TenantHousesProvider({BoardingHouseService? service}) : _service = service;

  BoardingHouseService? _service;

  BoardingHouseService get _client => _service ??= BoardingHouseService();

  StreamSubscription<List<BoardingHouse>>? _subscription;
  Map<String, BoardingHouse> _houses = const <String, BoardingHouse>{};
  bool _isLoading = true;
  String? _errorMessage;
  bool _disposed = false;

  List<BoardingHouse> get houses => _houses.values.toList(growable: false);

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  void watchAll({bool force = false}) {
    if (!force && _subscription != null) return;
    _subscription?.cancel();
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    _subscription = _client.watchHouses().listen(
      (items) {
        _houses = <String, BoardingHouse>{
          for (final house in items) house.id: house,
        };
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

  void retry() => watchAll(force: true);

  BoardingHouse? houseById(String houseId) {
    if (houseId.trim().isEmpty) return null;
    return _houses[houseId.trim()];
  }

  BoardingHouse? houseForRoom(Room room) => houseById(room.effectiveHouseId);

  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _houses = const <String, BoardingHouse>{};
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
