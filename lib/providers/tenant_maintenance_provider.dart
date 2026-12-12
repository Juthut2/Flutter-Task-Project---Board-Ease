import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/maintenance_request.dart';
import '../models/tenant_snapshot.dart';
import '../services/data_errors.dart';
import '../services/maintenance_service.dart';

/// Live maintenance requests submitted by the signed-in tenant.
class TenantMaintenanceProvider extends ChangeNotifier {
  TenantMaintenanceProvider({MaintenanceService? service})
    // ignore: prefer_initializing_formals
    : _service = service;

  MaintenanceService? _service;

  /// Created on first use so the provider is safe to construct before
  /// Firebase is initialised (for example in widget tests).
  MaintenanceService get _client => _service ??= MaintenanceService();

  StreamSubscription<List<MaintenanceRequest>>? _subscription;
  List<MaintenanceRequest> _requests = const <MaintenanceRequest>[];
  bool _isLoading = true;
  String? _errorMessage;
  String? _tenantId;
  AppUser? _user;
  int _generation = 0;
  bool _disposed = false;

  List<MaintenanceRequest> get requests => _requests;

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  /// The tenant uid currently being watched, if any.
  String? get tenantId => _tenantId;

  /// Re-subscribes whenever the authenticated tenant changes and clears every
  /// cached request on sign-out or when an owner is signed in.
  void syncWithUser(AppUser? user) {
    if (user == null || !user.isTenant || user.uid.isEmpty) {
      _user = null;
      _clear();
      return;
    }
    _user = user;
    if (user.uid == _tenantId) return;
    _requests = const <MaintenanceRequest>[];
    _tenantId = user.uid;
    _start(user.uid);
  }

  void watchMine(String tenantId, {bool force = false}) {
    if (tenantId.isEmpty) return;
    if (!force && _tenantId == tenantId && _subscription != null) return;
    if (_tenantId != tenantId) _requests = const <MaintenanceRequest>[];
    _tenantId = tenantId;
    _start(tenantId);
  }

  void retry() {
    final tenantId = _tenantId;
    if (tenantId == null) return;
    watchMine(tenantId, force: true);
  }

  void _start(String tenantId) {
    _subscription?.cancel();
    final generation = ++_generation;
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    _subscription = _client
        .watchTenantRequests(tenantId)
        .listen(
          (items) {
            if (generation != _generation) return;
            _requests = items;
            _isLoading = false;
            _errorMessage = null;
            _safeNotify();
          },
          onError: (Object error) {
            if (generation != _generation) return;
            logDataError(error);
            _subscription = null;
            _errorMessage = friendlyDataMessage(error);
            _isLoading = false;
            _safeNotify();
          },
          onDone: () {
            if (generation != _generation) return;
            _subscription = null;
            _isLoading = false;
            _safeNotify();
          },
        );
  }

  void _clear() {
    if (_tenantId == null &&
        _subscription == null &&
        _requests.isEmpty &&
        !_isLoading &&
        _errorMessage == null) {
      return;
    }
    _tenantId = null;
    _user = null;
    _subscription?.cancel();
    _subscription = null;
    _generation++;
    _requests = const <MaintenanceRequest>[];
    _isLoading = false;
    _errorMessage = null;
    _safeNotify();
  }

  Future<void> create({
    required String roomId,
    required String houseId,
    required String ownerId,
    required String title,
    required String description,
    String? photoUrl,
  }) {
    final tenantId = _tenantId;
    final user = _user;
    if (tenantId == null || user == null) {
      throw const MaintenanceFailure(
        'Sign in again to submit a maintenance request.',
      );
    }
    return _client.createRequest(
      roomId: roomId,
      houseId: houseId,
      ownerId: ownerId,
      tenantId: tenantId,
      tenantSnapshot: TenantSnapshot.fromUser(user),
      title: title,
      description: description,
      photoUrl: photoUrl,
    );
  }

  /// Cancels the live stream and drops cached rows, e.g. on sign-out.
  void stop() => _clear();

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
