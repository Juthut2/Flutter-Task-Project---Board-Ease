import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/payment.dart';
import '../services/data_errors.dart';
import '../services/payment_service.dart';

/// Live payment records used by the owner dashboard.
class PaymentsProvider extends ChangeNotifier {
  PaymentsProvider({PaymentService? service})
    : _service = service ?? PaymentService();

  final PaymentService _service;

  StreamSubscription<List<Payment>>? _subscription;
  List<Payment> _payments = const <Payment>[];
  bool _isLoading = true;
  String? _errorMessage;
  String? _houseId;
  String? _ownerId;
  int _generation = 0;
  bool _disposed = false;

  List<Payment> get payments => _payments;

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  /// Watches only the payments that belong to [houseId].
  void watchHouse(
    String houseId, {
    required String ownerId,
    bool force = false,
  }) {
    if (houseId.isEmpty || ownerId.isEmpty) return;
    if (!force &&
        _houseId == houseId &&
        _ownerId == ownerId &&
        _subscription != null) {
      return;
    }
    _houseId = houseId;
    _ownerId = ownerId;
    _subscription?.cancel();
    final generation = ++_generation;
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    _subscription = _service
        .watchHousePayments(houseId, ownerId: ownerId)
        .listen(
          (items) {
            if (generation != _generation) return;
            _payments = items;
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

  void retry() {
    final houseId = _houseId;
    final ownerId = _ownerId;
    if (houseId == null || ownerId == null) return;
    watchHouse(houseId, ownerId: ownerId, force: true);
  }

  Future<void> decide(
    Payment payment, {
    required bool approve,
    String? rejectionReason,
  }) {
    return _service.decide(
      paymentId: payment.id,
      approve: approve,
      rejectionReason: rejectionReason,
    );
  }

  int get pendingCount =>
      _payments.where((item) => item.status == PaymentStatus.pending).length;

  int pendingCountFor(Set<String> roomIds) => _payments
      .where(
        (item) =>
            item.status == PaymentStatus.pending &&
            roomIds.contains(item.roomId),
      )
      .length;

  /// Cancels the live stream and drops cached rows, e.g. on sign-out.
  void stop() {
    _generation++;
    _houseId = null;
    _ownerId = null;
    _subscription?.cancel();
    _subscription = null;
    _payments = const <Payment>[];
    _isLoading = false;
    _errorMessage = null;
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
