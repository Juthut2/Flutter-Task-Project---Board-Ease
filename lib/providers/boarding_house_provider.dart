import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/boarding_house.dart';
import '../services/boarding_house_service.dart';
import '../services/data_errors.dart';

/// Owns the signed-in owner's live boarding houses and the current selection.
///
/// An owner may have several houses. Owner screens watch only the selected
/// house, so switching houses re-scopes rooms, requests, payments, and finance.
class BoardingHouseProvider extends ChangeNotifier {
  // ignore: prefer_initializing_formals
  BoardingHouseProvider({BoardingHouseService? service}) : _service = service;

  BoardingHouseService? _service;

  BoardingHouseService get _data => _service ??= BoardingHouseService();

  StreamSubscription<List<BoardingHouse>>? _subscription;
  List<BoardingHouse> _houses = const <BoardingHouse>[];
  String? _selectedHouseId;
  bool _isLoading = false;
  String? _errorMessage;
  String? _ownerId;
  bool _disposed = false;

  List<BoardingHouse> get houses => _houses;

  String? get selectedHouseId => _selectedHouseId;

  /// The current house, or the first house when nothing is selected.
  BoardingHouse? get house {
    if (_houses.isEmpty) return null;
    final selected = _selectedHouseId;
    if (selected != null) {
      for (final item in _houses) {
        if (item.id == selected) return item;
      }
    }
    return _houses.first;
  }

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  String? get ownerId => _ownerId;

  /// True when the owner has no usable house or the selected one is incomplete.
  bool get needsSetup {
    final current = house;
    return current == null || !current.setupComplete;
  }

  /// True once the provider has started listening for this owner.
  bool isTracking(String ownerId) =>
      _ownerId == ownerId && _subscription != null;

  /// Starts or refreshes the live house stream for [ownerId].
  void watchOwner(String ownerId, {bool force = false}) {
    if (!force && _ownerId == ownerId && _subscription != null) return;
    _ownerId = ownerId;
    _subscription?.cancel();
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    _subscription = _data
        .watchOwnerHouses(ownerId)
        .listen(
          (houses) {
            _houses = houses;
            _ensureSelection();
            _isLoading = false;
            _errorMessage = null;
            _safeNotify();
          },
          onError: (Object error) {
            logDataError(error);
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

  /// Follows the authenticated owner and clears state for every other user.
  void syncWithUser(AppUser? user) {
    if (user == null || !user.isOwner) {
      clear();
      return;
    }
    watchOwner(user.uid);
  }

  /// Selects one of the owner's houses. Unknown or foreign IDs are ignored.
  void selectHouse(String houseId) {
    if (_selectedHouseId == houseId) return;
    if (!_houses.any((item) => item.id == houseId)) return;
    _selectedHouseId = houseId;
    _safeNotify();
  }

  void retry() {
    final ownerId = _ownerId;
    if (ownerId == null) return;
    watchOwner(ownerId, force: true);
  }

  Future<BoardingHouse> saveHouse(BoardingHouse house) async {
    final saved = await _data.saveHouse(house);
    final existing = _houses.any((item) => item.id == saved.id);
    if (existing) {
      _houses = <BoardingHouse>[
        for (final item in _houses) item.id == saved.id ? saved : item,
      ];
    } else {
      _houses = <BoardingHouse>[saved, ..._houses];
      _selectedHouseId = saved.id;
    }
    if (_selectedHouseId == null ||
        !_houses.any((item) => item.id == _selectedHouseId)) {
      _selectedHouseId = saved.id;
    }
    _safeNotify();
    return saved;
  }

  Future<void> setActive(BoardingHouse house, {required bool active}) async {
    final saved = await _data.saveHouse(house.copyWith(isActive: active));
    _houses = <BoardingHouse>[
      for (final item in _houses) item.id == saved.id ? saved : item,
    ];
    _safeNotify();
  }

  void clear() {
    if (_subscription == null &&
        _ownerId == null &&
        _houses.isEmpty &&
        !_isLoading &&
        _errorMessage == null) {
      return;
    }
    _subscription?.cancel();
    _subscription = null;
    _ownerId = null;
    _houses = const <BoardingHouse>[];
    _selectedHouseId = null;
    _isLoading = false;
    _errorMessage = null;
    _safeNotify();
  }

  void _ensureSelection() {
    if (_houses.isEmpty) {
      _selectedHouseId = null;
      return;
    }
    final stillThere = _houses.any((item) => item.id == _selectedHouseId);
    if (stillThere) return;
    final complete = _houses.where((item) => item.setupComplete).toList();
    if (complete.isNotEmpty) {
      _selectedHouseId = complete.first.id;
      return;
    }
    // A migrated owner can briefly see both the archived legacy owner-UID
    // document and its auto-ID replacement. Never default onboarding to the
    // legacy document when the replacement is available.
    final currentShape = _houses
        .where((item) => item.id != item.ownerId && !item.archived)
        .toList();
    _selectedHouseId = currentShape.isNotEmpty
        ? currentShape.first.id
        : _houses.first.id;
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    _subscription = null;
    super.dispose();
  }
}
